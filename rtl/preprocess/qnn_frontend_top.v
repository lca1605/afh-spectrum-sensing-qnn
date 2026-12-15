`timescale 1ns/1ps

// Nối tiền xử lý từng FFT bin với bộ gom frame feature cho QNN.
module qnn_frontend_top #(
    parameter SAMPLE_WIDTH=16, parameter FEATURE_WIDTH=8,
    parameter FEATURE_COUNT=256, parameter INPUT_OFFSET=16,
    parameter SCALE_NUM=4, parameter SCALE_SHIFT=0
) (
    input wire clk, input wire reset, input wire valid_i,
    input wire signed [SAMPLE_WIDTH-1:0] fft_re_i,
    input wire signed [SAMPLE_WIDTH-1:0] fft_im_i,
    output wire feature_valid_o,
    output wire signed [FEATURE_WIDTH-1:0] feature_o,
    output wire frame_valid_o,
    output wire [FEATURE_COUNT*FEATURE_WIDTH-1:0] frame_o
);
    // Xử lý độc lập từng FFT bin thành feature.
    qnn_preprocess_top #(
        .SAMPLE_WIDTH(SAMPLE_WIDTH), .FEATURE_WIDTH(FEATURE_WIDTH),
        .INPUT_OFFSET(INPUT_OFFSET), .SCALE_NUM(SCALE_NUM),
        .SCALE_SHIFT(SCALE_SHIFT)
    ) preprocess (
        .clk(clk), .reset(reset), .valid_i(valid_i),
        .fft_re_i(fft_re_i), .fft_im_i(fft_im_i),
        .valid_o(feature_valid_o), .feature_o(feature_o)
    );
    // Đóng gói các feature theo đúng thứ tự bin.
    feature_frame_buffer #(
        .FEATURE_WIDTH(FEATURE_WIDTH), .FEATURE_COUNT(FEATURE_COUNT)
    ) frame_buffer (
        .clk(clk), .reset(reset), .valid_i(feature_valid_o),
        .feature_i(feature_o), .frame_valid_o(frame_valid_o), .frame_o(frame_o)
    );
endmodule
