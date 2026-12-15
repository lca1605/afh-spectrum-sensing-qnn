`timescale 1ns/1ps

// Lưu hopset và chọn kênh hợp lệ bằng điểm bắt đầu giả ngẫu nhiên từ LFSR.
module hopset_manager #(
    parameter CHANNEL_COUNT = 16,
    parameter CHANNEL_INDEX_WIDTH = 4,
    parameter MIN_ACTIVE_CHANNELS = 4,
    parameter LFSR_WIDTH = 16,
    parameter [LFSR_WIDTH-1:0] DEFAULT_SEED = 16'h1ACE
) (
    input  wire clk,
    input  wire reset,
    input  wire map_valid_i,
    input  wire [CHANNEL_COUNT-1:0] channel_enable_map_i,
    input  wire seed_valid_i,
    input  wire [LFSR_WIDTH-1:0] seed_i,
    input  wire hop_request_i,
    output reg hop_valid_o,
    output reg [CHANNEL_INDEX_WIDTH-1:0] hop_channel_o,
    output reg [CHANNEL_COUNT-1:0] active_map_o,
    output reg [CHANNEL_INDEX_WIDTH:0] active_count_o,
    output wire hopset_empty_o,
    output wire hopset_degraded_o
);
    // Trạng thái chọn kênh: LFSR, kênh hiện tại và kết quả tìm tổ hợp.
    reg [LFSR_WIDTH-1:0] lfsr;
    reg current_valid;
    reg selection_found;
    reg [CHANNEL_INDEX_WIDTH-1:0] selected_channel;
    integer channel_index;
    integer search_offset;
    integer candidate_index;

    // Tap của LFSR 16 bit; seed 0 được thay bằng DEFAULT_SEED.
    wire lfsr_feedback = lfsr[LFSR_WIDTH-1] ^ lfsr[LFSR_WIDTH-3] ^
                         lfsr[LFSR_WIDTH-4] ^ lfsr[LFSR_WIDTH-6];
    assign hopset_empty_o = (active_count_o == 0);
    assign hopset_degraded_o = (active_count_o < MIN_ACTIVE_CHANNELS);

    // Đếm số bit 1 trong active map để tạo cờ empty/degraded.
    always @* begin
        active_count_o = 0;
        for (channel_index = 0; channel_index < CHANNEL_COUNT;
             channel_index = channel_index + 1)
            active_count_o = active_count_o + active_map_o[channel_index];
    end

    // Tìm vòng từ vị trí LFSR và tránh lặp kênh nếu còn lựa chọn khác.
    always @* begin
        selection_found = 1'b0;
        selected_channel = 0;
        for (search_offset = 0; search_offset < CHANNEL_COUNT;
             search_offset = search_offset + 1) begin
            candidate_index = (lfsr[CHANNEL_INDEX_WIDTH-1:0] + search_offset)
                              % CHANNEL_COUNT;
            if (!selection_found && active_map_o[candidate_index] &&
                (!current_valid || (active_count_o == 1) ||
                 (candidate_index != hop_channel_o))) begin
                selection_found = 1'b1;
                selected_channel = candidate_index[CHANNEL_INDEX_WIDTH-1:0];
            end
        end
    end

    // Ưu tiên cập nhật map; chỉ hop khi không có map update cùng clock.
    always @(posedge clk) begin
        if (reset) begin
            active_map_o <= {CHANNEL_COUNT{1'b1}};
            lfsr <= DEFAULT_SEED;
            current_valid <= 1'b0;
            hop_valid_o <= 1'b0;
            hop_channel_o <= 0;
        end else begin
            hop_valid_o <= 1'b0;
            if (map_valid_i) begin
                active_map_o <= channel_enable_map_i;
                if (current_valid && !channel_enable_map_i[hop_channel_o])
                    current_valid <= 1'b0;
            end
            if (seed_valid_i)
                lfsr <= (seed_i == 0) ? DEFAULT_SEED : seed_i;
            else if (hop_request_i && !map_valid_i) begin
                lfsr <= {lfsr[LFSR_WIDTH-2:0], lfsr_feedback};
                if (selection_found) begin
                    hop_channel_o <= selected_channel;
                    hop_valid_o <= 1'b1;
                    current_valid <= 1'b1;
                end
            end
        end
    end
endmodule
