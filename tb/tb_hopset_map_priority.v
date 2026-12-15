`timescale 1ns/1ps

module tb_hopset_map_priority;
    reg clk = 0;
    reg reset = 1;
    reg map_valid_i = 0;
    reg [7:0] channel_enable_map_i = 0;
    reg hop_request_i = 0;
    wire hop_valid_o;
    wire [2:0] hop_channel_o;

    hopset_manager #(.CHANNEL_COUNT(8), .CHANNEL_INDEX_WIDTH(3)) dut (
        .clk(clk), .reset(reset),
        .map_valid_i(map_valid_i), .channel_enable_map_i(channel_enable_map_i),
        .seed_valid_i(1'b0), .seed_i(16'h0000),
        .hop_request_i(hop_request_i), .hop_valid_o(hop_valid_o),
        .hop_channel_o(hop_channel_o), .active_map_o(), .active_count_o(),
        .hopset_empty_o(), .hopset_degraded_o());

    always #5 clk = ~clk;

    initial begin
        repeat (3) @(posedge clk);
        reset = 0;

        // A new one-channel map and a hop request arrive together. The update
        // must win, and the old all-enabled map must not produce an output.
        @(negedge clk);
        channel_enable_map_i = 8'b1000_0000;
        map_valid_i = 1;
        hop_request_i = 1;
        @(negedge clk);
        map_valid_i = 0;
        hop_request_i = 0;
        #1;
        if (hop_valid_o) $fatal(1, "hop escaped during map update");

        @(negedge clk); hop_request_i = 1;
        @(negedge clk); hop_request_i = 0;
        #1;
        if (!hop_valid_o || hop_channel_o !== 7)
            $fatal(1, "new map was not used after update");

        $display("PASS: map update has priority over simultaneous hop request");
        $finish;
    end
endmodule
