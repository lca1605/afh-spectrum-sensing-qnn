`timescale 1ns/1ps

// Nhánh thích nghi sau FFT: cùng một luồng feature đi vào QNN và bộ đánh giá kênh.
module afh_adaptive_top #(
    parameter SAMPLE_WIDTH        = 16,
    parameter FEATURE_COUNT       = 256,
    parameter CHANNEL_COUNT       = 16,
    parameter BINS_PER_CHANNEL    = 16,
    parameter CHANNEL_INDEX_WIDTH = 4,
    parameter QNN_FC_LANES        = 8
) (
    input  wire                                      clk,
    input  wire                                      reset,
    input  wire                                      fft_valid_i,
    input  wire signed [SAMPLE_WIDTH-1:0]            fft_re_i,
    input  wire signed [SAMPLE_WIDTH-1:0]            fft_im_i,
    input  wire                                      seed_valid_i,
    input  wire [15:0]                               seed_i,
    input  wire                                      hop_request_i,
    output wire                                      feature_valid_o,
    output wire signed [7:0]                         feature_o,
    output wire                                      frame_valid_o,
    output wire [FEATURE_COUNT*8-1:0]                frame_o,
    output wire                                      qnn_busy_o,
    output wire                                      qnn_done_o,
    output wire [2:0]                                class_o,
    output wire [39:0]                               scores_o,
    output wire [31:0]                               latency_cycles_o,
    output wire                                      dropped_frame_o,
    output wire                                      map_update_valid_o,
    output wire [CHANNEL_COUNT-1:0]                  candidate_map_o,
    output wire signed [7:0]                         noise_floor_o,
    output wire [CHANNEL_COUNT*8-1:0]                channel_levels_o,
    output wire                                      analysis_overrun_o,
    output wire                                      hop_valid_o,
    output wire [CHANNEL_INDEX_WIDTH-1:0]            hop_channel_o,
    output wire [CHANNEL_COUNT-1:0]                  active_map_o,
    output wire [CHANNEL_INDEX_WIDTH:0]              active_count_o,
    output wire                                      hopset_empty_o,
    output wire                                      hopset_degraded_o
);
    // Nhánh A: phân loại toàn bộ phổ bằng CNN INT8.
    afh_qnn_top #(
        .SAMPLE_WIDTH(SAMPLE_WIDTH),
        .FEATURE_COUNT(FEATURE_COUNT),
        .QNN_FC_LANES(QNN_FC_LANES)
    ) qnn_path (
        .clk(clk), .reset(reset),
        .fft_valid_i(fft_valid_i), .fft_re_i(fft_re_i), .fft_im_i(fft_im_i),
        .feature_valid_o(feature_valid_o), .feature_o(feature_o),
        .frame_valid_o(frame_valid_o), .frame_o(frame_o),
        .qnn_busy_o(qnn_busy_o), .qnn_done_o(qnn_done_o),
        .class_o(class_o), .scores_o(scores_o),
        .latency_cycles_o(latency_cycles_o),
        .dropped_frame_o(dropped_frame_o)
    );

    // Nhánh B: theo dõi mức từng kênh và chọn kênh nhảy.
    channel_hopset_top #(
        .FEATURE_WIDTH(8), .CHANNEL_COUNT(CHANNEL_COUNT),
        .BINS_PER_CHANNEL(BINS_PER_CHANNEL),
        .CHANNEL_INDEX_WIDTH(CHANNEL_INDEX_WIDTH)
    ) adaptive_hopset (
        .clk(clk), .reset(reset),
        .feature_valid_i(feature_valid_o), .feature_i(feature_o),
        .seed_valid_i(seed_valid_i), .seed_i(seed_i),
        .hop_request_i(hop_request_i),
        .policy_class_valid_i(qnn_done_o),
        .policy_class_i(class_o), .policy_scores_i(scores_o),
        .map_update_valid_o(map_update_valid_o),
        .candidate_map_o(candidate_map_o),
        .noise_floor_o(noise_floor_o),
        .channel_levels_o(channel_levels_o),
        .analysis_overrun_o(analysis_overrun_o),
        .hop_valid_o(hop_valid_o), .hop_channel_o(hop_channel_o),
        .active_map_o(active_map_o), .active_count_o(active_count_o),
        .hopset_empty_o(hopset_empty_o),
        .hopset_degraded_o(hopset_degraded_o)
    );
endmodule
