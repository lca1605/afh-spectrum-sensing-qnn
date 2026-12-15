`timescale 1ns/1ps

module tb_channel_hopset_top;
    localparam CHANNEL_COUNT = 8;
    localparam BINS_PER_CHANNEL = 2;
    localparam INDEX_WIDTH = 3;

    reg clk = 0;
    reg reset;
    reg feature_valid_i;
    reg signed [7:0] feature_i;
    reg seed_valid_i;
    reg [15:0] seed_i;
    reg hop_request_i;
    wire map_update_valid_o;
    wire [CHANNEL_COUNT-1:0] candidate_map_o;
    wire signed [7:0] noise_floor_o;
    wire [CHANNEL_COUNT*8-1:0] channel_levels_o;
    wire analysis_overrun_o;
    wire hop_valid_o;
    wire [INDEX_WIDTH-1:0] hop_channel_o;
    wire [CHANNEL_COUNT-1:0] active_map_o;
    wire [INDEX_WIDTH:0] active_count_o;
    wire hopset_empty_o;
    wire hopset_degraded_o;
    integer channel_number;
    integer bin_number;
    integer sample_number;
    integer hop_number;

    channel_hopset_top #(
        .CHANNEL_COUNT(CHANNEL_COUNT),
        .BINS_PER_CHANNEL(BINS_PER_CHANNEL),
        .CHANNEL_INDEX_WIDTH(INDEX_WIDTH),
        .MIN_ACTIVE_CHANNELS(3),
        .BAD_MARGIN(12), .GOOD_MARGIN(8),
        .BAD_FRAMES(2), .GOOD_FRAMES(3)
    ) dut (
        .clk(clk), .reset(reset),
        .feature_valid_i(feature_valid_i), .feature_i(feature_i),
        .seed_valid_i(seed_valid_i), .seed_i(seed_i),
        .hop_request_i(hop_request_i),
        .map_update_valid_o(map_update_valid_o),
        .candidate_map_o(candidate_map_o), .noise_floor_o(noise_floor_o),
        .channel_levels_o(channel_levels_o),
        .analysis_overrun_o(analysis_overrun_o),
        .hop_valid_o(hop_valid_o), .hop_channel_o(hop_channel_o),
        .active_map_o(active_map_o), .active_count_o(active_count_o),
        .hopset_empty_o(hopset_empty_o),
        .hopset_degraded_o(hopset_degraded_o)
    );

    always #5 clk = ~clk;

    task send_frame;
        input integer background;
        input integer hot_channel;
        input integer hot_level;
        begin
            sample_number = 0;
            for (channel_number = 0; channel_number < CHANNEL_COUNT;
                 channel_number = channel_number + 1) begin
                for (bin_number = 0; bin_number < BINS_PER_CHANNEL;
                     bin_number = bin_number + 1) begin
                    // One deliberate valid gap verifies that indexing advances
                    // only for accepted features.
                    if (sample_number == 5) begin
                        @(negedge clk);
                        feature_valid_i = 1'b0;
                        feature_i = 0;
                    end
                    @(negedge clk);
                    feature_valid_i = 1'b1;
                    if (channel_number == hot_channel)
                        feature_i = hot_level;
                    else
                        feature_i = background;
                    sample_number = sample_number + 1;
                end
            end
            @(negedge clk);
            feature_valid_i = 1'b0;
            feature_i = 0;

            while (!map_update_valid_o) @(posedge clk);
            // The manager samples the mapper's valid pulse on this edge.
            @(posedge clk);
            #1;
            if (analysis_overrun_o) $fatal(1, "analysis overrun");
        end
    endtask

    task request_hop;
        begin
            @(negedge clk); hop_request_i = 1'b1;
            @(negedge clk); hop_request_i = 1'b0;
            #1;
        end
    endtask

    initial begin
        reset = 1;
        feature_valid_i = 0;
        feature_i = 0;
        seed_valid_i = 0;
        seed_i = 16'h2468;
        hop_request_i = 0;
        repeat (3) @(posedge clk);
        reset = 0;

        send_frame(-20, -1, 0);
        if (noise_floor_o !== -20 || candidate_map_o !== 8'hff ||
            active_map_o !== 8'hff)
            $fatal(1, "initial noise floor/map");

        // A uniform background rise must move the floor, not blacklist every
        // channel as if each one were a narrow interferer.
        send_frame(-8, -1, 0);
        if (noise_floor_o !== -8 || active_map_o !== 8'hff)
            $fatal(1, "uniform background tracking");

        // Channel 2 needs two consecutive bad frames before exclusion.
        send_frame(-8, 2, 24);
        if (active_map_o !== 8'hff)
            $fatal(1, "channel excluded too early");
        send_frame(-8, 2, 24);
        if (active_map_o !== 8'hfb || active_count_o !== 7)
            $fatal(1, "channel 2 was not excluded");

        for (hop_number = 0; hop_number < 12; hop_number = hop_number + 1) begin
            request_hop();
            if (!hop_valid_o || !active_map_o[hop_channel_o] ||
                hop_channel_o == 2)
                $fatal(1, "hop used excluded channel");
        end

        // Three consecutive good frames are required for re-entry.
        send_frame(-8, -1, 0);
        if (active_map_o !== 8'hfb) $fatal(1, "re-enabled after one frame");
        send_frame(-8, -1, 0);
        if (active_map_o !== 8'hfb) $fatal(1, "re-enabled after two frames");
        send_frame(-8, -1, 0);
        if (active_map_o !== 8'hff) $fatal(1, "channel 2 did not recover");

        send_frame(4, -1, 0);
        if (noise_floor_o !== 4 || active_map_o !== 8'hff)
            $fatal(1, "second uniform background rise");

        $display("PASS: adaptive noise floor, hysteresis, recovery and valid hops verified");
        $finish;
    end
endmodule
