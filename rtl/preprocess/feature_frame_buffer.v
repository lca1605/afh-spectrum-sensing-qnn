`timescale 1ns/1ps

// Collect FEATURE_COUNT valid scalar features into one packed QNN frame.
// Feature 0 occupies the least-significant FEATURE_WIDTH bits.
module feature_frame_buffer #(
    parameter FEATURE_WIDTH = 8,
    parameter FEATURE_COUNT = 256
) (
    input wire clk, input wire reset, input wire valid_i,
    input wire signed [FEATURE_WIDTH-1:0] feature_i,
    output reg frame_valid_o,
    output reg [FEATURE_COUNT*FEATURE_WIDTH-1:0] frame_o
);
    localparam FRAME_WIDTH = FEATURE_COUNT * FEATURE_WIDTH;
    reg [FRAME_WIDTH-1:0] frame_work;
    reg [FRAME_WIDTH-1:0] frame_next;
    integer feature_index;

    always @* begin
        frame_next = frame_work;
        frame_next[feature_index*FEATURE_WIDTH +: FEATURE_WIDTH] = feature_i;
    end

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
