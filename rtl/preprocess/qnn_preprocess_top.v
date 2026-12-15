`timescale 1ns/1ps

// QNN preprocessing pipeline boundary.
// Input: one signed complex FFT bin per clock.
// Output: one signed INT8 feature per clock after a fixed three-clock latency.
module qnn_preprocess_top #(
    parameter SAMPLE_WIDTH = 16,
    parameter POWER_WIDTH  = 2 * SAMPLE_WIDTH + 1,
    parameter LOG_WIDTH    = 6,
    parameter FEATURE_WIDTH = 8,
    parameter INPUT_OFFSET = 16,
    parameter SCALE_NUM    = 8,
    parameter SCALE_SHIFT  = 0
) (
    input  wire                              clk,
    input  wire                              reset,
    input  wire                              valid_i,
    input  wire signed [SAMPLE_WIDTH-1:0]    fft_re_i,
    input  wire signed [SAMPLE_WIDTH-1:0]    fft_im_i,
    output wire                              valid_o,
    output wire signed [FEATURE_WIDTH-1:0]   feature_o
);

    wire                   power_valid;
    wire [POWER_WIDTH-1:0] power_value;
    wire                   log_valid;
    wire                   power_is_zero;
    wire [LOG_WIDTH-1:0]   log_value;

    complex_power #(
        .SAMPLE_WIDTH(SAMPLE_WIDTH),
        .POWER_WIDTH(POWER_WIDTH)
    ) power_stage (
        .clk(clk),
        .reset(reset),
        .valid_i(valid_i),
        .fft_re_i(fft_re_i),
        .fft_im_i(fft_im_i),
        .valid_o(power_valid),
        .power_o(power_value)
    );

    log2_floor #(
        .IN_WIDTH(POWER_WIDTH),
        .OUT_WIDTH(LOG_WIDTH)
    ) log_stage (
        .clk(clk),
        .reset(reset),
        .valid_i(power_valid),
        .value_i(power_value),
        .valid_o(log_valid),
        .zero_o(power_is_zero),
        .log2_o(log_value)
    );

    affine_quantizer #(
        .IN_WIDTH(LOG_WIDTH),
        .OUT_WIDTH(FEATURE_WIDTH),
        .INPUT_OFFSET(INPUT_OFFSET),
        .SCALE_NUM(SCALE_NUM),
        .SCALE_SHIFT(SCALE_SHIFT)
    ) quantizer_stage (
        .clk(clk),
        .reset(reset),
        .valid_i(log_valid),
        .value_i(log_value),
        .valid_o(valid_o),
        .value_o(feature_o)
    );

endmodule
