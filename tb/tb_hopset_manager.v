`timescale 1ns/1ps
module tb_hopset_manager;
    localparam CHANNEL_COUNT = 8;
    localparam INDEX_WIDTH = 3;
    reg clk = 0;
    reg reset, map_valid_i, seed_valid_i, hop_request_i;
    reg [CHANNEL_COUNT-1:0] channel_enable_map_i;
    reg [15:0] seed_i;
    wire hop_valid_o;
    wire [INDEX_WIDTH-1:0] hop_channel_o;
    wire [CHANNEL_COUNT-1:0] active_map_o;
    wire [INDEX_WIDTH:0] active_count_o;
    wire hopset_empty_o, hopset_degraded_o;
    integer hop_number, previous_channel;

    hopset_manager #(.CHANNEL_COUNT(CHANNEL_COUNT),
        .CHANNEL_INDEX_WIDTH(INDEX_WIDTH), .MIN_ACTIVE_CHANNELS(3)) dut (
        .clk(clk), .reset(reset), .map_valid_i(map_valid_i),
        .channel_enable_map_i(channel_enable_map_i),
        .seed_valid_i(seed_valid_i), .seed_i(seed_i),
        .hop_request_i(hop_request_i), .hop_valid_o(hop_valid_o),
        .hop_channel_o(hop_channel_o), .active_map_o(active_map_o),
        .active_count_o(active_count_o), .hopset_empty_o(hopset_empty_o),
        .hopset_degraded_o(hopset_degraded_o));
    always #5 clk = ~clk;

    task load_map;
        input [CHANNEL_COUNT-1:0] new_map;
        begin
            @(negedge clk); channel_enable_map_i = new_map; map_valid_i = 1'b1;
            @(negedge clk); map_valid_i = 1'b0;
        end
    endtask
    task request_hop;
        begin
            @(negedge clk); hop_request_i = 1'b1;
            @(negedge clk); hop_request_i = 1'b0; #1;
        end
    endtask

    initial begin
        reset = 1; map_valid_i = 0; channel_enable_map_i = 0;
        seed_valid_i = 0; seed_i = 0; hop_request_i = 0;
        previous_channel = -1;
        repeat (3) @(posedge clk); reset = 0; #1;
        if (active_map_o !== 8'hff || active_count_o !== 8 ||
            hopset_empty_o || hopset_degraded_o) $fatal(1, "reset state");

        load_map(8'b0010_1101); // channels 0, 2, 3, 5
        if (active_count_o !== 4 || hopset_degraded_o)
            $fatal(1, "four-channel status");
        for (hop_number = 0; hop_number < 16; hop_number = hop_number + 1) begin
            request_hop();
            if (!hop_valid_o || !active_map_o[hop_channel_o])
                $fatal(1, "disabled channel %0d", hop_channel_o);
            if (previous_channel == hop_channel_o)
                $fatal(1, "repeated channel %0d", hop_channel_o);
            previous_channel = hop_channel_o;
        end

        load_map(8'b0100_0000);
        if (active_count_o !== 1 || !hopset_degraded_o || hopset_empty_o)
            $fatal(1, "one-channel status");
        request_hop();
        if (!hop_valid_o || hop_channel_o !== 6) $fatal(1, "single channel");
        request_hop();
        if (!hop_valid_o || hop_channel_o !== 6) $fatal(1, "single repeat");

        load_map(8'b0000_0000); request_hop();
        if (hop_valid_o || !hopset_empty_o || !hopset_degraded_o)
            $fatal(1, "empty hopset");

        @(negedge clk); seed_valid_i = 1; seed_i = 0;
        @(negedge clk); seed_valid_i = 0;
        load_map(8'b1000_0010); request_hop();
        if (!hop_valid_o || !active_map_o[hop_channel_o])
            $fatal(1, "zero seed recovery");

        $display("PASS: hopset map, health flags, seeded selection and empty handling verified");
        $finish;
    end
endmodule
