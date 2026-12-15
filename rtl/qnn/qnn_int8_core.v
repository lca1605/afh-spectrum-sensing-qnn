`timescale 1ns/1ps

// CNN INT8 tuần tự, khớp artifact AFH5: Conv1 -> Conv2 -> FC -> argmax.
// Thứ tự class: 0 free, 1 normal, 2 tone, 3 sweep, 4 barrage.
module qnn_int8_core #(
    parameter FEATURE_COUNT = 256,
    parameter CLASS_COUNT = 5,
    // Number of fully-connected INT8 products accumulated per clock.
    // Eight lanes cut FC latency by 8x while adding only seven multipliers.
    parameter FC_LANES = 8
) (
    input  wire                                  clk,
    input  wire                                  reset,
    input  wire                                  frame_valid_i,
    input  wire [FEATURE_COUNT*8-1:0]            frame_i,
    output reg                                   busy_o,
    output reg                                   done_o,
    output reg [2:0]                             class_o,
    output reg [CLASS_COUNT*8-1:0]               scores_o,
    output reg [31:0]                            latency_cycles_o
);
    // Kích thước mạng phải khớp checkpoint và các ROM trong rtl/weights.
    localparam CONV1_CHANNELS = 16;
    localparam CONV2_CHANNELS = 32;
    localparam KERNEL_SIZE = 3;
    localparam CONV1_VALUES = CONV1_CHANNELS * FEATURE_COUNT;
    localparam CONV2_VALUES = CONV2_CHANNELS * FEATURE_COUNT;
    localparam FC_INPUTS = CONV2_VALUES;

    // Mỗi trạng thái xử lý tuần tự một tầng để giảm số bộ nhân phần cứng.
    localparam S_IDLE  = 3'd0;
    localparam S_LOAD  = 3'd1;
    localparam S_CONV1 = 3'd2;
    localparam S_CONV2 = 3'd3;
    localparam S_FC    = 3'd4;

`include "rtl/weights/afh5_quant_params.vh"

    // Activation RAM và bản sao frame input đang được xử lý.
    reg [2:0] state;
    reg [FEATURE_COUNT*8-1:0] frame_latched;
    reg signed [7:0] input_mem [0:FEATURE_COUNT-1];
    reg signed [7:0] conv1_mem [0:CONV1_VALUES-1];
    reg signed [7:0] conv2_mem [0:CONV2_VALUES-1];

    // ROM trọng số INT8 và bias INT32 được export từ Python.
    reg signed [7:0] conv1_weight_mem [0:47];
    reg signed [31:0] conv1_bias_mem [0:15];
    reg signed [7:0] conv2_weight_mem [0:1535];
    reg signed [31:0] conv2_bias_mem [0:31];
    reg signed [7:0] fc_weight_mem [0:40959];
    reg signed [31:0] fc_bias_mem [0:4];

    // Bộ đếm vị trí/channel cho từng tầng và các vòng lặp tổ hợp.
    integer conv1_channel, conv1_position;
    integer conv2_channel, conv2_position;
    integer fc_class, fc_index, fc_lane;
    integer load_index;
    integer k1, input_position1;
    integer channel2, k2, input_position2;

    // Accumulator rộng tránh tràn trước khi requantize về INT8.
    reg signed [63:0] conv1_acc_comb;
    reg signed [63:0] conv2_acc_comb;
    reg signed [7:0] conv1_value_comb;
    reg signed [7:0] conv2_value_comb;
    reg signed [63:0] fc_acc;
    reg signed [63:0] fc_acc_next;
    reg signed [7:0] fc_score_comb;
    reg signed [7:0] best_score;
    reg [2:0] best_class;
    reg [31:0] cycle_count;

    // Nạp toàn bộ tham số mạng; thứ tự flatten phải khớp script export.
    initial begin
        $readmemh("rtl/weights/afh5_conv1_weight.mem", conv1_weight_mem);
        $readmemh("rtl/weights/afh5_conv1_bias.mem", conv1_bias_mem);
        $readmemh("rtl/weights/afh5_conv2_weight.mem", conv2_weight_mem);
        $readmemh("rtl/weights/afh5_conv2_bias.mem", conv2_bias_mem);
        $readmemh("rtl/weights/afh5_fc_weight.mem", fc_weight_mem);
        $readmemh("rtl/weights/afh5_fc_bias.mem", fc_bias_mem);
    end

    // Nhân hai INT8 có dấu, trả kết quả 16 bit.
    function signed [15:0] multiply_int8;
        input signed [7:0] left;
        input signed [7:0] right;
        begin
            multiply_int8 = left * right;
        end
    endfunction

    // Chuẩn hóa feature thô bằng hệ số Q30 rồi saturation về INT8.
    function signed [7:0] normalize_feature;
        input signed [7:0] raw_value;
        reg signed [63:0] raw_extended;
        reg signed [63:0] fixed_value;
        reg signed [63:0] rounded_value;
        begin
            raw_extended = raw_value;
            fixed_value = raw_extended * INPUT_GAIN_Q + INPUT_OFFSET_Q;
            if (fixed_value >= 0)
                rounded_value = (fixed_value + 64'sd536870912) >>> Q_SHIFT;
            else
                rounded_value = -(((-fixed_value) + 64'sd536870912) >>> Q_SHIFT);
            if (rounded_value > 127)
                normalize_feature = 8'sd127;
            else if (rounded_value < -127)
                normalize_feature = -8'sd127;
            else
                normalize_feature = rounded_value[7:0];
        end
    endfunction

    // Đổi accumulator sang scale của tầng sau; tùy chọn ReLU và saturation.
    function signed [7:0] requantize;
        input signed [63:0] accumulator;
        input signed [31:0] multiplier;
        input relu_enable;
        reg signed [63:0] product;
        reg signed [63:0] rounded_value;
        begin
            product = accumulator * multiplier;
            if (product >= 0)
                rounded_value = (product + 64'sd536870912) >>> Q_SHIFT;
            else
                rounded_value = -(((-product) + 64'sd536870912) >>> Q_SHIFT);
            if (relu_enable && (rounded_value < 0))
                requantize = 8'sd0;
            else if (rounded_value > 127)
                requantize = 8'sd127;
            else if (rounded_value < -127)
                requantize = -8'sd127;
            else
                requantize = rounded_value[7:0];
        end
    endfunction

    // Một output Conv1: bias + kernel 3 điểm, padding bằng 0.
    always @* begin
        conv1_acc_comb = $signed(conv1_bias_mem[conv1_channel]);
        for (k1 = 0; k1 < KERNEL_SIZE; k1 = k1 + 1) begin
            input_position1 = conv1_position + k1 - 1;
            if ((input_position1 >= 0) && (input_position1 < FEATURE_COUNT))
                conv1_acc_comb = conv1_acc_comb + multiply_int8(
                    input_mem[input_position1],
                    conv1_weight_mem[conv1_channel*KERNEL_SIZE+k1]
                );
        end
        conv1_value_comb = requantize(conv1_acc_comb, CONV1_MULT_Q, 1'b1);
    end

    // Một output Conv2: cộng kernel của toàn bộ 16 channel đầu vào.
    always @* begin
        conv2_acc_comb = $signed(conv2_bias_mem[conv2_channel]);
        for (channel2 = 0; channel2 < CONV1_CHANNELS; channel2 = channel2 + 1) begin
            for (k2 = 0; k2 < KERNEL_SIZE; k2 = k2 + 1) begin
                input_position2 = conv2_position + k2 - 1;
                if ((input_position2 >= 0) && (input_position2 < FEATURE_COUNT))
                    conv2_acc_comb = conv2_acc_comb + multiply_int8(
                        conv1_mem[channel2*FEATURE_COUNT+input_position2],
                        conv2_weight_mem[(conv2_channel*CONV1_CHANNELS+channel2)*KERNEL_SIZE+k2]
                    );
            end
        end
        conv2_value_comb = requantize(conv2_acc_comb, CONV2_MULT_Q, 1'b1);
    end

    // Cộng FC_LANES tích mỗi clock cho class hiện tại.
    always @* begin
        fc_acc_next = fc_acc;
        for (fc_lane = 0; fc_lane < FC_LANES; fc_lane = fc_lane + 1) begin
            if (fc_index + fc_lane < FC_INPUTS)
                fc_acc_next = fc_acc_next + multiply_int8(
                    conv2_mem[fc_index+fc_lane],
                    fc_weight_mem[fc_class*FC_INPUTS+fc_index+fc_lane]
                );
        end
        fc_score_comb = requantize(fc_acc_next, FC_MULT_Q, 1'b0);
    end

    // FSM chính: latch frame, chạy hai convolution, FC, argmax và phát done.
    always @(posedge clk) begin
        if (reset) begin
            state <= S_IDLE;
            busy_o <= 1'b0;
            done_o <= 1'b0;
            class_o <= 0;
            scores_o <= 0;
            latency_cycles_o <= 0;
            cycle_count <= 0;
            conv1_channel <= 0;
            conv1_position <= 0;
            conv2_channel <= 0;
            conv2_position <= 0;
            fc_class <= 0;
            fc_index <= 0;
            fc_acc <= 0;
            best_score <= -8'sd127;
            best_class <= 0;
            load_index <= 0;
            frame_latched <= 0;
        end else begin
            done_o <= 1'b0;
            if (state != S_IDLE)
                cycle_count <= cycle_count + 1'b1;
            case (state)
                S_IDLE: begin
                    busy_o <= 1'b0;
                    if (frame_valid_i) begin
                        frame_latched <= frame_i;
                        busy_o <= 1'b1;
                        cycle_count <= 0;
                        load_index <= 0;
                        scores_o <= 0;
                        state <= S_LOAD;
                    end
                end
                S_LOAD: begin
                    input_mem[load_index] <= normalize_feature(
                        $signed(frame_latched[load_index*8 +: 8])
                    );
                    if (load_index == FEATURE_COUNT-1) begin
                        load_index <= 0;
                        conv1_channel <= 0;
                        conv1_position <= 0;
                        state <= S_CONV1;
                    end else begin
                        load_index <= load_index + 1;
                    end
                end
                S_CONV1: begin
                    conv1_mem[conv1_channel*FEATURE_COUNT+conv1_position] <= conv1_value_comb;
                    if (conv1_position == FEATURE_COUNT-1) begin
                        conv1_position <= 0;
                        if (conv1_channel == CONV1_CHANNELS-1) begin
                            conv1_channel <= 0;
                            conv2_channel <= 0;
                            conv2_position <= 0;
                            state <= S_CONV2;
                        end else begin
                            conv1_channel <= conv1_channel + 1;
                        end
                    end else begin
                        conv1_position <= conv1_position + 1;
                    end
                end
                S_CONV2: begin
                    conv2_mem[conv2_channel*FEATURE_COUNT+conv2_position] <= conv2_value_comb;
                    if (conv2_position == FEATURE_COUNT-1) begin
                        conv2_position <= 0;
                        if (conv2_channel == CONV2_CHANNELS-1) begin
                            conv2_channel <= 0;
                            fc_class <= 0;
                            fc_index <= 0;
                            fc_acc <= $signed(fc_bias_mem[0]);
                            best_score <= -8'sd127;
                            best_class <= 0;
                            state <= S_FC;
                        end else begin
                            conv2_channel <= conv2_channel + 1;
                        end
                    end else begin
                        conv2_position <= conv2_position + 1;
                    end
                end
                S_FC: begin
                    if (fc_index + FC_LANES >= FC_INPUTS) begin
                        scores_o[fc_class*8 +: 8] <= fc_score_comb;
                        if ((fc_class == 0) || ($signed(fc_score_comb) > $signed(best_score))) begin
                            best_score <= fc_score_comb;
                            best_class <= fc_class[2:0];
                        end
                        if (fc_class == CLASS_COUNT-1) begin
                            if ($signed(fc_score_comb) > $signed(best_score))
                                class_o <= fc_class[2:0];
                            else
                                class_o <= best_class;
                            busy_o <= 1'b0;
                            done_o <= 1'b1;
                            latency_cycles_o <= cycle_count + 1'b1;
                            state <= S_IDLE;
                        end else begin
                            fc_class <= fc_class + 1;
                            fc_index <= 0;
                            fc_acc <= $signed(fc_bias_mem[fc_class+1]);
                        end
                    end else begin
                        fc_index <= fc_index + FC_LANES;
                        fc_acc <= fc_acc_next;
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
