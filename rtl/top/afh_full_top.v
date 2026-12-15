`timescale 1ns/1ps

// Top-level số hoàn chỉnh: I/Q -> FFT -> QNN và quản lý hopset.
// Backpressure dừng nhận frame mới cho tới khi QNN xử lý xong frame hiện tại.
module afh_full_top #(
    parameter SAMPLE_WIDTH = 16,
    parameter QNN_FC_LANES = 8
) (
    input  wire                          clk,
    input  wire                          reset,
    input  wire                          use_generator_i,
    input  wire                          generator_enable_i,
    input  wire                          iq_valid_i,
    output wire                          iq_ready_o,
    input  wire signed [SAMPLE_WIDTH-1:0] iq_i_i,
    input  wire signed [SAMPLE_WIDTH-1:0] iq_q_i,
    input  wire                          seed_valid_i,
    input  wire [15:0]                   seed_i,
    input  wire                          hop_request_i,
    output wire                          system_busy_o,
    output wire                          fft_valid_o,
    output wire signed [SAMPLE_WIDTH-1:0] fft_re_o,
    output wire signed [SAMPLE_WIDTH-1:0] fft_im_o,
    output wire [7:0]                    fft_bin_index_o,
    output wire                          feature_valid_o,
    output wire signed [7:0]             feature_o,
    output wire                          qnn_busy_o,
    output wire                          qnn_done_o,
    output wire [2:0]                    class_o,
    output wire [39:0]                   scores_o,
    output wire [31:0]                   latency_cycles_o,
    output wire                          dropped_frame_o,
    output wire                          map_update_valid_o,
    output wire [15:0]                   candidate_map_o,
    output wire signed [7:0]             noise_floor_o,
    output wire                          analysis_overrun_o,
    output wire                          hop_valid_o,
    output wire [3:0]                    hop_channel_o,
    output wire [15:0]                   active_map_o,
    output wire [4:0]                    active_count_o,
    output wire                          hopset_empty_o,
    output wire                          hopset_degraded_o
);
    // Luồng I/Q nội bộ giữa bộ chọn nguồn, framer và FFT.
    wire frontend_valid;
    wire frontend_iq_ready;
    wire frontend_ready;
    wire frontend_last;
    wire signed [SAMPLE_WIDTH-1:0] frontend_i;
    wire signed [SAMPLE_WIDTH-1:0] frontend_q;
    wire fft_input_ready;
    wire [7:0] unused_sample_index;
    wire unused_frame_start;
    wire unused_frame_valid;
    wire [2047:0] unused_frame;
    wire [127:0] unused_channel_levels;

    // 1: cho phép nhận một frame mới; 0: chờ QNN hoàn tất frame trước.
    reg accept_frame;

    assign frontend_ready = fft_input_ready && accept_frame;
    assign iq_ready_o = frontend_iq_ready && accept_frame;
    assign system_busy_o = !accept_frame;

    // Khóa input ngay sau mẫu cuối và mở lại khi QNN phát done.
    always @(posedge clk) begin
        if (reset)
            accept_frame <= 1'b1;
        else begin
            if (frontend_valid && frontend_ready && frontend_last)
                accept_frame <= 1'b0;
            if (qnn_done_o)
                accept_frame <= 1'b1;
        end
    end

    // Khối 1: chọn/tạo I/Q và gắn chỉ số 0..255 cho frame.
    iq_frontend_top #(
        .SAMPLE_WIDTH(SAMPLE_WIDTH), .FRAME_SAMPLES(256), .INDEX_WIDTH(8)
    ) input_path (
        .clk(clk), .reset(reset),
        .use_generator_i(use_generator_i),
        .generator_enable_i(generator_enable_i && accept_frame),
        .iq_valid_i(iq_valid_i && accept_frame), .iq_ready_o(frontend_iq_ready),
        .iq_i_i(iq_i_i), .iq_q_i(iq_q_i),
        .fft_valid_o(frontend_valid), .fft_ready_i(frontend_ready),
        .fft_i_o(frontend_i), .fft_q_o(frontend_q),
        .fft_frame_start_o(unused_frame_start),
        .fft_frame_last_o(frontend_last),
        .fft_sample_index_o(unused_sample_index)
    );

    // Khối 2: biến 256 mẫu miền thời gian thành 256 FFT bin.
    fft256_fixed #(.SAMPLE_WIDTH(SAMPLE_WIDTH)) fft_core (
        .clk(clk), .reset(reset),
        .valid_i(frontend_valid && accept_frame), .ready_o(fft_input_ready),
        .i_i(frontend_i), .q_i(frontend_q),
        .valid_o(fft_valid_o), .re_o(fft_re_o), .im_o(fft_im_o),
        .bin_index_o(fft_bin_index_o), .busy_o()
    );

    // Khối 3: dùng FFT bin cho QNN và đánh giá hopset song song.
    afh_adaptive_top #(
        .SAMPLE_WIDTH(SAMPLE_WIDTH), .FEATURE_COUNT(256),
        .CHANNEL_COUNT(16), .BINS_PER_CHANNEL(16),
        .CHANNEL_INDEX_WIDTH(4), .QNN_FC_LANES(QNN_FC_LANES)
    ) adaptive_path (
        .clk(clk), .reset(reset),
        .fft_valid_i(fft_valid_o), .fft_re_i(fft_re_o), .fft_im_i(fft_im_o),
        .seed_valid_i(seed_valid_i), .seed_i(seed_i),
        .hop_request_i(hop_request_i),
        .feature_valid_o(feature_valid_o), .feature_o(feature_o),
        .frame_valid_o(unused_frame_valid), .frame_o(unused_frame),
        .qnn_busy_o(qnn_busy_o), .qnn_done_o(qnn_done_o),
        .class_o(class_o), .scores_o(scores_o),
        .latency_cycles_o(latency_cycles_o),
        .dropped_frame_o(dropped_frame_o),
        .map_update_valid_o(map_update_valid_o),
        .candidate_map_o(candidate_map_o), .noise_floor_o(noise_floor_o),
        .channel_levels_o(unused_channel_levels),
        .analysis_overrun_o(analysis_overrun_o),
        .hop_valid_o(hop_valid_o), .hop_channel_o(hop_channel_o),
        .active_map_o(active_map_o), .active_count_o(active_count_o),
        .hopset_empty_o(hopset_empty_o),
        .hopset_degraded_o(hopset_degraded_o)
    );
endmodule
