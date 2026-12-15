`timescale 1ns/1ps

// FFT radix-2 DIT 256 điểm, fixed-point, output theo thứ tự tần số tự nhiên.
// Input được ghi theo thứ tự đảo bit; đường tính 32 bit giữ phần tăng biên độ.
module fft256_fixed #(
    parameter SAMPLE_WIDTH = 16,
    parameter INTERNAL_WIDTH = 32
) (
    input  wire                               clk,
    input  wire                               reset,
    input  wire                               valid_i,
    output wire                               ready_o,
    input  wire signed [SAMPLE_WIDTH-1:0]     i_i,
    input  wire signed [SAMPLE_WIDTH-1:0]     q_i,
    output reg                                valid_o,
    output reg signed [SAMPLE_WIDTH-1:0]      re_o,
    output reg signed [SAMPLE_WIDTH-1:0]      im_o,
    output reg [7:0]                          bin_index_o,
    output wire                               busy_o
);
    // FSM: nạp 256 mẫu, chạy 8 tầng butterfly, rồi phát 256 bin.
    localparam S_LOAD = 2'd0;
    localparam S_FFT  = 2'd1;
    localparam S_OUT  = 2'd2;

    reg [1:0] state;
    reg [7:0] load_index;
    reg [2:0] stage_index;
    reg [6:0] butterfly_index;
    reg [7:0] output_index;

    // RAM làm việc tại chỗ; mỗi butterfly đọc/ghi hai phần tử.
    reg signed [INTERNAL_WIDTH-1:0] data_re [0:255];
    reg signed [INTERNAL_WIDTH-1:0] data_im [0:255];
    reg [31:0] twiddle_mem [0:127];

    // Chỉ số tổ hợp được suy ra từ stage_index và butterfly_index.
    integer half_size;
    integer group_size;
    integer group_number;
    integer position;
    integer index_a;
    integer index_b;
    integer twiddle_index;

    // Giá trị tạm của một butterfly; twiddle ở định dạng Q1.15.
    reg signed [15:0] twiddle_re;
    reg signed [15:0] twiddle_im;
    reg signed [INTERNAL_WIDTH-1:0] value_a_re;
    reg signed [INTERNAL_WIDTH-1:0] value_a_im;
    reg signed [INTERNAL_WIDTH-1:0] value_b_re;
    reg signed [INTERNAL_WIDTH-1:0] value_b_im;
    reg signed [2*INTERNAL_WIDTH-1:0] product_re_full;
    reg signed [2*INTERNAL_WIDTH-1:0] product_im_full;
    reg signed [INTERNAL_WIDTH-1:0] product_re;
    reg signed [INTERNAL_WIDTH-1:0] product_im;

    integer reset_index;

    // Đảo 8 bit địa chỉ để DIT FFT phát output theo natural order.
    function [7:0] bit_reverse8;
        input [7:0] value;
        integer bit_index;
        begin
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1)
                bit_reverse8[bit_index] = value[7-bit_index];
        end
    endfunction

    // Giới hạn đường 32 bit về SAMPLE_WIDTH, tránh wrap-around.
    function signed [SAMPLE_WIDTH-1:0] saturate_output;
        input signed [INTERNAL_WIDTH-1:0] value;
        reg signed [INTERNAL_WIDTH-1:0] maximum_value;
        reg signed [INTERNAL_WIDTH-1:0] minimum_value;
        begin
            maximum_value = (1 <<< (SAMPLE_WIDTH-1)) - 1;
            minimum_value = -(1 <<< (SAMPLE_WIDTH-1));
            if (value > maximum_value)
                saturate_output = maximum_value[SAMPLE_WIDTH-1:0];
            else if (value < minimum_value)
                saturate_output = minimum_value[SAMPLE_WIDTH-1:0];
            else
                saturate_output = value[SAMPLE_WIDTH-1:0];
        end
    endfunction

    // Hệ số sin/cos cố định, được tạo trước và nạp khi mô phỏng/tổng hợp.
    initial $readmemh("rtl/weights/fft256_twiddle_q15.mem", twiddle_mem);

    assign ready_o = (state == S_LOAD);
    assign busy_o = (state != S_LOAD) || (load_index != 0);

    // Logic tổ hợp tính địa chỉ, tích phức và hai output butterfly.
    always @* begin
        half_size = 1 << stage_index;
        group_size = half_size << 1;
        group_number = butterfly_index / half_size;
        position = butterfly_index % half_size;
        index_a = group_number * group_size + position;
        index_b = index_a + half_size;
        twiddle_index = position << (7-stage_index);

        twiddle_re = $signed(twiddle_mem[twiddle_index][31:16]);
        twiddle_im = $signed(twiddle_mem[twiddle_index][15:0]);
        value_a_re = data_re[index_a];
        value_a_im = data_im[index_a];
        value_b_re = data_re[index_b];
        value_b_im = data_im[index_b];
        if (twiddle_index == 0) begin
            product_re_full = 0;
            product_im_full = 0;
            product_re = value_b_re;
            product_im = value_b_im;
        end else begin
            product_re_full = value_b_re * twiddle_re - value_b_im * twiddle_im;
            product_im_full = value_b_re * twiddle_im + value_b_im * twiddle_re;
            product_re = product_re_full >>> 15;
            product_im = product_im_full >>> 15;
        end
    end

    // FSM tuần tự điều khiển nạp input, ghi butterfly và phát output.
    always @(posedge clk) begin
        if (reset) begin
            state <= S_LOAD;
            load_index <= 0;
            stage_index <= 0;
            butterfly_index <= 0;
            output_index <= 0;
            valid_o <= 1'b0;
            re_o <= 0;
            im_o <= 0;
            bin_index_o <= 0;
            for (reset_index = 0; reset_index < 256; reset_index = reset_index + 1) begin
                data_re[reset_index] <= 0;
                data_im[reset_index] <= 0;
            end
        end else begin
            valid_o <= 1'b0;
            case (state)
                S_LOAD: begin
                    if (valid_i) begin
                        data_re[bit_reverse8(load_index)] <= $signed(i_i);
                        data_im[bit_reverse8(load_index)] <= $signed(q_i);
                        if (load_index == 8'd255) begin
                            load_index <= 0;
                            stage_index <= 0;
                            butterfly_index <= 0;
                            state <= S_FFT;
                        end else begin
                            load_index <= load_index + 1'b1;
                        end
                    end
                end
                S_FFT: begin
                    data_re[index_a] <= $signed(value_a_re) + $signed(product_re);
                    data_im[index_a] <= $signed(value_a_im) + $signed(product_im);
                    data_re[index_b] <= $signed(value_a_re) - $signed(product_re);
                    data_im[index_b] <= $signed(value_a_im) - $signed(product_im);
                    if (butterfly_index == 7'd127) begin
                        butterfly_index <= 0;
                        if (stage_index == 3'd7) begin
                            output_index <= 0;
                            state <= S_OUT;
                        end else begin
                            stage_index <= stage_index + 1'b1;
                        end
                    end else begin
                        butterfly_index <= butterfly_index + 1'b1;
                    end
                end
                S_OUT: begin
                    valid_o <= 1'b1;
                    re_o <= saturate_output(data_re[output_index]);
                    im_o <= saturate_output(data_im[output_index]);
                    bin_index_o <= output_index;
                    if (output_index == 8'd255) begin
                        output_index <= 0;
                        state <= S_LOAD;
                    end else begin
                        output_index <= output_index + 1'b1;
                    end
                end
                default: state <= S_LOAD;
            endcase
        end
    end
endmodule
