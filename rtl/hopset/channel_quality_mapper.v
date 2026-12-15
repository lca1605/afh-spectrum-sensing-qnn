`timescale 1ns/1ps

// Chia 256 feature thành 16 kênh, ước lượng noise floor và tạo bản đồ kênh tốt.
// Hai bank cho phép thu frame mới trong khi phân tích frame trước.
module channel_quality_mapper #(
    parameter FEATURE_WIDTH       = 8,
    parameter CHANNEL_COUNT       = 16,
    parameter BINS_PER_CHANNEL    = 16,
    parameter CHANNEL_INDEX_WIDTH = 4,
    parameter BAD_MARGIN          = 12,
    parameter GOOD_MARGIN         = 8,
    parameter BAD_FRAMES          = 2,
    parameter GOOD_FRAMES         = 3,
    parameter COUNTER_WIDTH       = 4,
    parameter ACC_WIDTH           = 16
) (
    input  wire                                      clk,
    input  wire                                      reset,
    input  wire                                      feature_valid_i,
    input  wire signed [FEATURE_WIDTH-1:0]           feature_i,
    output reg                                       map_valid_o,
    output reg  [CHANNEL_COUNT-1:0]                  channel_enable_map_o,
    output reg signed [FEATURE_WIDTH-1:0]            noise_floor_o,
    output reg  [CHANNEL_COUNT*FEATURE_WIDTH-1:0]    channel_levels_o,
    output reg                                       analysis_overrun_o
);
    // Bộ thu: cộng BINS_PER_CHANNEL feature để lấy mức trung bình từng kênh.
    reg signed [ACC_WIDTH-1:0] channel_sum;
    integer bin_index;
    integer collect_channel;
    reg write_bank;

    // Double buffer: một bank đang ghi, bank còn lại có thể đang phân tích.
    reg signed [FEATURE_WIDTH-1:0] level_bank_0 [0:CHANNEL_COUNT-1];
    reg signed [FEATURE_WIDTH-1:0] level_bank_1 [0:CHANNEL_COUNT-1];

    // Bốn mức nhỏ nhất dùng để ước lượng noise floor của frame.
    reg signed [FEATURE_WIDTH-1:0] minimum_0;
    reg signed [FEATURE_WIDTH-1:0] minimum_1;
    reg signed [FEATURE_WIDTH-1:0] minimum_2;
    reg signed [FEATURE_WIDTH-1:0] minimum_3;

    // Bộ phân tích duyệt một channel mỗi clock sau khi thu xong frame.
    reg analysis_busy;
    reg analysis_bank;
    reg signed [FEATURE_WIDTH-1:0] analysis_noise_floor;
    integer analysis_channel;

    // Bộ đếm hysteresis độc lập cho việc loại và phục hồi từng kênh.
    reg [COUNTER_WIDTH-1:0] bad_count [0:CHANNEL_COUNT-1];
    reg [COUNTER_WIDTH-1:0] good_count [0:CHANNEL_COUNT-1];

    integer reset_index;
    integer average_value;
    integer temp_0;
    integer temp_1;
    integer temp_2;
    integer temp_3;
    integer temp_swap;
    integer computed_floor;
    integer current_level;
    integer current_floor;

    // Một always duy nhất quản lý cả thu feature và phân tích bank hoàn chỉnh.
    always @(posedge clk) begin
        if (reset) begin
            channel_sum <= 0;
            bin_index <= 0;
            collect_channel <= 0;
            write_bank <= 1'b0;
            minimum_0 <= 127;
            minimum_1 <= 127;
            minimum_2 <= 127;
            minimum_3 <= 127;
            analysis_busy <= 1'b0;
            analysis_bank <= 1'b0;
            analysis_noise_floor <= 0;
            analysis_channel <= 0;
            map_valid_o <= 1'b0;
            channel_enable_map_o <= {CHANNEL_COUNT{1'b1}};
            noise_floor_o <= 0;
            channel_levels_o <= 0;
            analysis_overrun_o <= 1'b0;
            for (reset_index = 0; reset_index < CHANNEL_COUNT;
                 reset_index = reset_index + 1) begin
                level_bank_0[reset_index] <= 0;
                level_bank_1[reset_index] <= 0;
                bad_count[reset_index] <= 0;
                good_count[reset_index] <= 0;
            end
        end else begin
            map_valid_o <= 1'b0;
            analysis_overrun_o <= 1'b0;

            // Collection remains active while the previous frame is analysed.
            // Valid gaps do not advance either the bin or channel index.
            if (feature_valid_i) begin
                if (bin_index == BINS_PER_CHANNEL - 1) begin
                    average_value = ($signed(channel_sum) + $signed(feature_i)) /
                                    BINS_PER_CHANNEL;
                    if (!write_bank)
                        level_bank_0[collect_channel] <= average_value;
                    else
                        level_bank_1[collect_channel] <= average_value;
                    channel_sum <= 0;
                    bin_index <= 0;

                    // Insert this channel into the four-lowest-level tracker.
                    temp_0 = $signed(minimum_0);
                    temp_1 = $signed(minimum_1);
                    temp_2 = $signed(minimum_2);
                    temp_3 = $signed(minimum_3);
                    if (average_value < temp_3) begin
                        temp_3 = average_value;
                        if (temp_3 < temp_2) begin
                            temp_swap = temp_2; temp_2 = temp_3; temp_3 = temp_swap;
                        end
                        if (temp_2 < temp_1) begin
                            temp_swap = temp_1; temp_1 = temp_2; temp_2 = temp_swap;
                        end
                        if (temp_1 < temp_0) begin
                            temp_swap = temp_0; temp_0 = temp_1; temp_1 = temp_swap;
                        end
                    end

                    if (collect_channel == CHANNEL_COUNT - 1) begin
                        computed_floor = (temp_0 + temp_1 + temp_2 + temp_3) / 4;
                        noise_floor_o <= computed_floor;
                        minimum_0 <= 127;
                        minimum_1 <= 127;
                        minimum_2 <= 127;
                        minimum_3 <= 127;
                        collect_channel <= 0;
                        write_bank <= !write_bank;

                        if (analysis_busy) begin
                            analysis_overrun_o <= 1'b1;
                        end else begin
                            analysis_busy <= 1'b1;
                            analysis_bank <= write_bank;
                            analysis_noise_floor <= computed_floor;
                            analysis_channel <= 0;
                        end
                    end else begin
                        minimum_0 <= temp_0;
                        minimum_1 <= temp_1;
                        minimum_2 <= temp_2;
                        minimum_3 <= temp_3;
                        collect_channel <= collect_channel + 1;
                    end
                end else begin
                    channel_sum <= $signed(channel_sum) + $signed(feature_i);
                    bin_index <= bin_index + 1;
                end
            end

            // One channel is evaluated per clock.  With the default 16x16
            // layout this finishes long before the next 256-feature frame.
            if (analysis_busy) begin
                if (!analysis_bank)
                    current_level = $signed(level_bank_0[analysis_channel]);
                else
                    current_level = $signed(level_bank_1[analysis_channel]);
                current_floor = $signed(analysis_noise_floor);
                channel_levels_o[analysis_channel*FEATURE_WIDTH +: FEATURE_WIDTH]
                    <= current_level[FEATURE_WIDTH-1:0];

                if (current_level >= current_floor + BAD_MARGIN) begin
                    good_count[analysis_channel] <= 0;
                    if (bad_count[analysis_channel] >= BAD_FRAMES - 1) begin
                        bad_count[analysis_channel] <= BAD_FRAMES;
                        channel_enable_map_o[analysis_channel] <= 1'b0;
                    end else begin
                        bad_count[analysis_channel] <= bad_count[analysis_channel] + 1'b1;
                    end
                end else if (current_level <= current_floor + GOOD_MARGIN) begin
                    bad_count[analysis_channel] <= 0;
                    if (good_count[analysis_channel] >= GOOD_FRAMES - 1) begin
                        good_count[analysis_channel] <= GOOD_FRAMES;
                        channel_enable_map_o[analysis_channel] <= 1'b1;
                    end else begin
                        good_count[analysis_channel] <= good_count[analysis_channel] + 1'b1;
                    end
                end else begin
                    bad_count[analysis_channel] <= 0;
                    good_count[analysis_channel] <= 0;
                end

                if (analysis_channel == CHANNEL_COUNT - 1) begin
                    analysis_channel <= 0;
                    analysis_busy <= 1'b0;
                    map_valid_o <= 1'b1;
                end else begin
                    analysis_channel <= analysis_channel + 1;
                end
            end
        end
    end
endmodule
