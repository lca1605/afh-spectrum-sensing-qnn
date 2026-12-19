`timescale 1ns/1ps

// Kết hợp candidate map của bộ đánh giá kênh với nhãn QNN.
// QNN không thay thế việc đo mức từng kênh; nó điều chỉnh độ rộng vùng loại
// kênh quanh các kênh đã bị mapper đánh dấu xấu.
module hop_policy #(
    parameter CHANNEL_COUNT = 16
) (
    input  wire                         clk,
    input  wire                         reset,
    input  wire                         map_valid_i,
    input  wire [CHANNEL_COUNT-1:0]     candidate_map_i,
    input  wire                         class_valid_i,
    input  wire [2:0]                   class_i,
    input  wire [39:0]                  scores_i,
    output reg                          map_valid_o,
    output reg  [CHANNEL_COUNT-1:0]     final_map_o
);
    reg [CHANNEL_COUNT-1:0] pending_map;
    reg [2:0] pending_class;
    reg [39:0] pending_scores;
    reg pending_map_valid;
    reg pending_class_valid;

    reg [CHANNEL_COUNT-1:0] policy_map;
    integer i;
    integer j;
    integer radius;

    // Class 0/1 giữ nguyên map. Class 2/3/4 mở rộng vùng cấm quanh mỗi kênh
    // xấu lần lượt 1/2/3 kênh về mỗi phía. Đây là phần đóng góp của QNN;
    // candidate_map vẫn là quyết định nền dựa trên mức kênh và noise floor.
    always @* begin
        policy_map = pending_map;
        radius = 0;
        case (pending_class)
            3'd2: radius = 1; // tone
            3'd3: radius = 2; // sweep
            3'd4: radius = 3; // barrage
            default: radius = 0; // free/normal
        endcase

        for (i = 0; i < CHANNEL_COUNT; i = i + 1) begin
            if (!pending_map[i]) begin
                for (j = -3; j <= 3; j = j + 1) begin
                    if ((j >= -radius) && (j <= radius) &&
                        (i + j >= 0) && (i + j < CHANNEL_COUNT))
                        policy_map[i+j] = 1'b0;
                end
            end
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            pending_map       <= {CHANNEL_COUNT{1'b1}};
            pending_class     <= 3'd0;
            pending_scores    <= 40'd0;
            pending_map_valid <= 1'b0;
            pending_class_valid <= 1'b0;
            map_valid_o       <= 1'b0;
            final_map_o       <= {CHANNEL_COUNT{1'b1}};
        end else begin
            map_valid_o <= 1'b0;

            if (map_valid_i) begin
                pending_map <= candidate_map_i;
                pending_map_valid <= 1'b1;
            end
            if (class_valid_i) begin
                pending_class <= class_i;
                pending_scores <= scores_i;
                pending_class_valid <= 1'b1;
            end

            // Nếu không có QNN nối vào (các testbench cũ), bypass để giữ hành vi
            // cũ.  Ở full top, qnn_done_o phát class_valid_i và hai kết quả được
            // ghép thành một map mới.
            if (pending_map_valid && pending_class_valid) begin
                final_map_o <= policy_map;
                map_valid_o <= 1'b1;
                pending_map_valid <= 1'b0;
                pending_class_valid <= 1'b0;
            end else if (map_valid_i &&
                         (class_valid_i !== 1'b0) &&
                         (class_valid_i !== 1'b1)) begin
                final_map_o <= candidate_map_i;
                map_valid_o <= 1'b1;
                pending_map_valid <= 1'b0;
            end
        end
    end
endmodule
