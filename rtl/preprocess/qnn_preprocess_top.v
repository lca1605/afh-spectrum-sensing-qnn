`timescale 1ns/1ps

// Pipeline ba clock: complex power -> log2 -> lượng tử affine INT8.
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

    // Dây valid/data giữa ba tầng; zero flag được giữ để tiện quan sát.
    wire                   power_valid;
    wire [POWER_WIDTH-1:0] power_value;
    wire                   log_valid;
    wire                   power_is_zero;
    wire [LOG_WIDTH-1:0]   log_value;

    // Tầng 1/3: FFT phức -> power không âm.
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

    // Tầng 2/3: nén dải động bằng log2 nguyên.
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

    // Tầng 3/3: scale và saturation về signed INT8.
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
