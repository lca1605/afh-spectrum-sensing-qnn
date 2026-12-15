`timescale 1ns/1ps

// Nhánh phân loại: FFT bin -> feature INT8 -> frame 256 phần tử -> CNN INT8.
module afh_qnn_top #(
    parameter SAMPLE_WIDTH = 16,
    parameter FEATURE_COUNT = 256,
    parameter QNN_FC_LANES = 8
) (
    input  wire                                  clk,
    input  wire                                  reset,
    input  wire                                  fft_valid_i,
    input  wire signed [SAMPLE_WIDTH-1:0]        fft_re_i,
    input  wire signed [SAMPLE_WIDTH-1:0]        fft_im_i,
    output wire                                  feature_valid_o,
    output wire signed [7:0]                     feature_o,
    output wire                                  frame_valid_o,
    output wire [FEATURE_COUNT*8-1:0]            frame_o,
    output wire                                  qnn_busy_o,
    output wire                                  qnn_done_o,
    output wire [2:0]                            class_o,
    output wire [39:0]                           scores_o,
    output wire [31:0]                           latency_cycles_o,
    output reg                                   dropped_frame_o
);
    // Tạo một feature cho mỗi FFT bin và gom đủ 256 feature.
    qnn_frontend_top #(
        .SAMPLE_WIDTH(SAMPLE_WIDTH),
        .FEATURE_WIDTH(8),
        .FEATURE_COUNT(FEATURE_COUNT),
        .INPUT_OFFSET(16),
        .SCALE_NUM(4),
        .SCALE_SHIFT(0)
    ) frontend (
        .clk(clk), .reset(reset), .valid_i(fft_valid_i),
        .fft_re_i(fft_re_i), .fft_im_i(fft_im_i),
        .feature_valid_o(feature_valid_o), .feature_o(feature_o),
        .frame_valid_o(frame_valid_o), .frame_o(frame_o)
    );

    // Chỉ nhận frame khi core rảnh; top đầy đủ đảm bảo backpressure này.
    qnn_int8_core #(
        .FEATURE_COUNT(FEATURE_COUNT), .CLASS_COUNT(5),
        .FC_LANES(QNN_FC_LANES)
    ) classifier (
        .clk(clk), .reset(reset),
        .frame_valid_i(frame_valid_o), .frame_i(frame_o),
        .busy_o(qnn_busy_o), .done_o(qnn_done_o),
        .class_o(class_o), .scores_o(scores_o),
        .latency_cycles_o(latency_cycles_o)
    );

    // Cờ chẩn đoán: frame tới đúng lúc classifier vẫn đang bận.
    always @(posedge clk) begin
        if (reset)
            dropped_frame_o <= 1'b0;
        else
            dropped_frame_o <= frame_valid_o && qnn_busy_o;
    end
endmodule
