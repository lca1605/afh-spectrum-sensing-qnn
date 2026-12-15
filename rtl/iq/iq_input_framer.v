`timescale 1ns/1ps

// Tầng đệm một mẫu, đánh số và đánh dấu đầu/cuối cho từng frame I/Q.
module iq_input_framer #(
    parameter SAMPLE_WIDTH  = 16,
    parameter FRAME_SAMPLES = 256,
    parameter INDEX_WIDTH   = 8
) (
    input  wire                          clk,
    input  wire                          reset,
    input  wire                          valid_i,
    output wire                          ready_o,
    input  wire signed [SAMPLE_WIDTH-1:0] i_i,
    input  wire signed [SAMPLE_WIDTH-1:0] q_i,
    output reg                           valid_o,
    input  wire                          ready_i,
    output reg signed [SAMPLE_WIDTH-1:0] i_o,
    output reg signed [SAMPLE_WIDTH-1:0] q_o,
    output reg                           frame_start_o,
    output reg                           frame_last_o,
    output reg [INDEX_WIDTH-1:0]         sample_index_o
);
    // Chỉ số của mẫu kế tiếp được chấp nhận trong frame hiện tại.
    reg [INDEX_WIDTH-1:0] write_index;

    // Có thể nhận mẫu nếu thanh ghi output trống hoặc sẽ được tiêu thụ clock này.
    assign ready_o = !valid_o || ready_i;

    // Chỉ tăng chỉ số khi một mẫu valid thực sự được nạp vào thanh ghi output.
    always @(posedge clk) begin
        if (reset) begin
            valid_o       <= 1'b0;
            i_o           <= 0;
            q_o           <= 0;
            frame_start_o <= 1'b0;
            frame_last_o  <= 1'b0;
            sample_index_o <= 0;
            write_index   <= 0;
        end else if (ready_o) begin
            valid_o <= valid_i;
            if (valid_i) begin
                i_o            <= i_i;
                q_o            <= q_i;
                sample_index_o <= write_index;
                frame_start_o  <= (write_index == 0);
                frame_last_o   <= (write_index == FRAME_SAMPLES - 1);
                if (write_index == FRAME_SAMPLES - 1)
                    write_index <= 0;
                else
                    write_index <= write_index + 1'b1;
            end else begin
                frame_start_o <= 1'b0;
                frame_last_o  <= 1'b0;
            end
        end
    end
endmodule
