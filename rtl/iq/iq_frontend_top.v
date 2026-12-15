`timescale 1ns/1ps

// Chọn nguồn I/Q ngoài hoặc bộ tạo thử, rồi đưa qua giao tiếp valid/ready tới FFT.
module iq_frontend_top #(
    parameter SAMPLE_WIDTH  = 16,
    parameter FRAME_SAMPLES = 256,
    parameter INDEX_WIDTH   = 8
) (
    input  wire                          clk,
    input  wire                          reset,
    input  wire                          use_generator_i,
    input  wire                          generator_enable_i,
    input  wire                          iq_valid_i,
    output wire                          iq_ready_o,
    input  wire signed [SAMPLE_WIDTH-1:0] iq_i_i,
    input  wire signed [SAMPLE_WIDTH-1:0] iq_q_i,
    output wire                          fft_valid_o,
    input  wire                          fft_ready_i,
    output wire signed [SAMPLE_WIDTH-1:0] fft_i_o,
    output wire signed [SAMPLE_WIDTH-1:0] fft_q_o,
    output wire                          fft_frame_start_o,
    output wire                          fft_frame_last_o,
    output wire [INDEX_WIDTH-1:0]        fft_sample_index_o
);
    // Tín hiệu từ nguồn thử và tín hiệu sau bộ chọn 2:1.
    wire gen_valid, gen_ready;
    wire signed [SAMPLE_WIDTH-1:0] gen_i, gen_q;
    wire selected_valid, selected_ready;
    wire signed [SAMPLE_WIDTH-1:0] selected_i, selected_q;

    // Multiplexer dữ liệu; ready chỉ trả về đúng nguồn đang được chọn.
    assign selected_valid = use_generator_i ? gen_valid : iq_valid_i;
    assign selected_i     = use_generator_i ? gen_i : iq_i_i;
    assign selected_q     = use_generator_i ? gen_q : iq_q_i;
    assign gen_ready      = use_generator_i && selected_ready;
    assign iq_ready_o     = !use_generator_i && selected_ready;

    // Nguồn nội bộ có thể tắt hoàn toàn khi dùng I/Q ngoài.
    iq_test_generator #(.SAMPLE_WIDTH(SAMPLE_WIDTH)) generator (
        .clk(clk), .reset(reset),
        .enable_i(generator_enable_i && use_generator_i),
        .ready_i(gen_ready), .valid_o(gen_valid), .i_o(gen_i), .q_o(gen_q)
    );

    // Tầng output giữ mẫu ổn định nếu FFT hạ ready.
    iq_input_framer #(
        .SAMPLE_WIDTH(SAMPLE_WIDTH), .FRAME_SAMPLES(FRAME_SAMPLES),
        .INDEX_WIDTH(INDEX_WIDTH)
    ) input_stage (
        .clk(clk), .reset(reset), .valid_i(selected_valid),
        .ready_o(selected_ready), .i_i(selected_i), .q_i(selected_q),
        .valid_o(fft_valid_o), .ready_i(fft_ready_i),
        .i_o(fft_i_o), .q_o(fft_q_o),
        .frame_start_o(fft_frame_start_o), .frame_last_o(fft_frame_last_o),
        .sample_index_o(fft_sample_index_o)
    );
endmodule
