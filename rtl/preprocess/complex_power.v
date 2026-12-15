`timescale 1ns/1ps

// Computes |X|^2 = Re(X)^2 + Im(X)^2.
// Throughput: one complex sample per clock.
// Latency: one clock.
module complex_power #(
    parameter SAMPLE_WIDTH = 16,
    parameter POWER_WIDTH  = 2 * SAMPLE_WIDTH + 1
) (
    input  wire                          clk,
    input  wire                          reset,
    input  wire                          valid_i,
    input  wire signed [SAMPLE_WIDTH-1:0] fft_re_i,
    input  wire signed [SAMPLE_WIDTH-1:0] fft_im_i,
    output reg                           valid_o,
    output reg  [POWER_WIDTH-1:0]        power_o
);

    wire signed [2*SAMPLE_WIDTH-1:0] re_product;
    wire signed [2*SAMPLE_WIDTH-1:0] im_product;
    wire        [2*SAMPLE_WIDTH-1:0] re_square;
    wire        [2*SAMPLE_WIDTH-1:0] im_square;

    assign re_product = fft_re_i * fft_re_i;
    assign im_product = fft_im_i * fft_im_i;
    assign re_square  = re_product;
    assign im_square  = im_product;

    always @(posedge clk) begin
        if (reset) begin
            valid_o <= 1'b0;
            power_o <= {POWER_WIDTH{1'b0}};
        end else begin
            valid_o <= valid_i;
            if (valid_i) begin
                power_o <= {{(POWER_WIDTH-2*SAMPLE_WIDTH){1'b0}}, re_square}
                         + {{(POWER_WIDTH-2*SAMPLE_WIDTH){1'b0}}, im_square};
            end
        end
    end

endmodule
