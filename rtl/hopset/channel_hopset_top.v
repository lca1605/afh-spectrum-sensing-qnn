`timescale 1ns/1ps

// Nối bộ đánh giá chất lượng kênh với bộ lưu/chọn hopset.
module channel_hopset_top #(
    parameter FEATURE_WIDTH       = 8,
    parameter CHANNEL_COUNT       = 16,
    parameter BINS_PER_CHANNEL    = 16,
    parameter CHANNEL_INDEX_WIDTH = 4,
    parameter MIN_ACTIVE_CHANNELS = 4,
    parameter BAD_MARGIN          = 12,
    parameter GOOD_MARGIN         = 8,
    parameter BAD_FRAMES          = 2,
    parameter GOOD_FRAMES         = 3
) (
    input  wire                                      clk,
    input  wire                                      reset,
    input  wire                                      feature_valid_i,
    input  wire signed [FEATURE_WIDTH-1:0]           feature_i,
    input  wire                                      seed_valid_i,
    input  wire [15:0]                               seed_i,
    input  wire                                      hop_request_i,
    input  wire                                      policy_class_valid_i,
    input  wire [2:0]                                policy_class_i,
    input  wire [39:0]                               policy_scores_i,
    output wire                                      map_update_valid_o,
    output wire [CHANNEL_COUNT-1:0]                  candidate_map_o,
    output wire signed [FEATURE_WIDTH-1:0]           noise_floor_o,
    output wire [CHANNEL_COUNT*FEATURE_WIDTH-1:0]    channel_levels_o,
    output wire                                      analysis_overrun_o,
    output wire                                      hop_valid_o,
    output wire [CHANNEL_INDEX_WIDTH-1:0]            hop_channel_o,
    output wire [CHANNEL_COUNT-1:0]                  active_map_o,
    output wire [CHANNEL_INDEX_WIDTH:0]              active_count_o,
    output wire                                      hopset_empty_o,
    output wire                                      hopset_degraded_o
);
    // Phân tích một frame feature và phát candidate map mới.
    channel_quality_mapper #(
        .FEATURE_WIDTH(FEATURE_WIDTH),
        .CHANNEL_COUNT(CHANNEL_COUNT),
        .BINS_PER_CHANNEL(BINS_PER_CHANNEL),
        .CHANNEL_INDEX_WIDTH(CHANNEL_INDEX_WIDTH),
        .BAD_MARGIN(BAD_MARGIN), .GOOD_MARGIN(GOOD_MARGIN),
        .BAD_FRAMES(BAD_FRAMES), .GOOD_FRAMES(GOOD_FRAMES)
    ) quality_mapper (
        .clk(clk), .reset(reset),
        .feature_valid_i(feature_valid_i), .feature_i(feature_i),
        .map_valid_o(map_update_valid_o),
        .channel_enable_map_o(candidate_map_o),
        .noise_floor_o(noise_floor_o),
        .channel_levels_o(channel_levels_o),
        .analysis_overrun_o(analysis_overrun_o)
    );

    wire [CHANNEL_COUNT-1:0] policy_map;
    wire policy_map_valid;

    hop_policy #(.CHANNEL_COUNT(CHANNEL_COUNT)) policy (
        .clk(clk), .reset(reset),
        .map_valid_i(map_update_valid_o),
        .candidate_map_i(candidate_map_o),
        .class_valid_i(policy_class_valid_i),
        .class_i(policy_class_i), .scores_i(policy_scores_i),
        .map_valid_o(policy_map_valid), .final_map_o(policy_map)
    );

    // Chốt candidate map và phục vụ các yêu cầu chọn kênh.
    hopset_manager #(
        .CHANNEL_COUNT(CHANNEL_COUNT),
        .CHANNEL_INDEX_WIDTH(CHANNEL_INDEX_WIDTH),
        .MIN_ACTIVE_CHANNELS(MIN_ACTIVE_CHANNELS),
        .LFSR_WIDTH(16)
    ) hopset (
        .clk(clk), .reset(reset),
        .map_valid_i(policy_map_valid),
        .channel_enable_map_i(policy_map),
        .seed_valid_i(seed_valid_i), .seed_i(seed_i),
        .hop_request_i(hop_request_i),
        .hop_valid_o(hop_valid_o), .hop_channel_o(hop_channel_o),
        .active_map_o(active_map_o), .active_count_o(active_count_o),
        .hopset_empty_o(hopset_empty_o),
        .hopset_degraded_o(hopset_degraded_o)
    );
endmodule
