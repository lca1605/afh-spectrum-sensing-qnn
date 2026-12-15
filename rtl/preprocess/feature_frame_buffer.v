`timescale 1ns/1ps

// Gom FEATURE_COUNT feature hợp lệ thành một bus; feature 0 nằm ở các bit thấp.
module feature_frame_buffer #(
    parameter FEATURE_WIDTH = 8,
    parameter FEATURE_COUNT = 256
) (
    input wire clk, input wire reset, input wire valid_i,
    input wire signed [FEATURE_WIDTH-1:0] feature_i,
    output reg frame_valid_o,
    output reg [FEATURE_COUNT*FEATURE_WIDTH-1:0] frame_o
);
    // frame_work giữ các feature đã nhận; frame_next gồm cả feature hiện tại.
    localparam FRAME_WIDTH = FEATURE_COUNT * FEATURE_WIDTH;
    reg [FRAME_WIDTH-1:0] frame_work;
    reg [FRAME_WIDTH-1:0] frame_next;
    integer feature_index;

    // Ghi feature mới vào đúng lát bit mà chưa thay đổi frame_work ngay lập tức.
    always @* begin
        frame_next = frame_work;
        frame_next[feature_index*FEATURE_WIDTH +: FEATURE_WIDTH] = feature_i;
    end

    // Chỉ đếm valid; phát frame_valid một clock khi đủ FEATURE_COUNT phần tử.
    always @(posedge clk) begin
        if (reset) begin
            frame_work <= {FRAME_WIDTH{1'b0}};
            frame_o <= {FRAME_WIDTH{1'b0}};
            frame_valid_o <= 1'b0;
            feature_index <= 0;
        end else begin
            frame_valid_o <= 1'b0;
            if (valid_i) begin
                frame_work <= frame_next;
                if (feature_index == FEATURE_COUNT - 1) begin
                    frame_o <= frame_next;
                    frame_valid_o <= 1'b1;
                    feature_index <= 0;
                end else begin
                    feature_index <= feature_index + 1;
                end
            end
        end
    end
endmodule
