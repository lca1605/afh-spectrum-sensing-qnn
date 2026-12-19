`timescale 1ns/1ps

module tb_hop_policy;
    reg clk=0, reset=1, map_valid=0, class_valid=0;
    reg [15:0] candidate_map=16'hfff7;
    reg [2:0] class_i=0;
    reg [39:0] scores_i=0;
    wire map_valid_o;
    wire [15:0] final_map;

    hop_policy dut (
        .clk(clk), .reset(reset), .map_valid_i(map_valid),
        .candidate_map_i(candidate_map), .class_valid_i(class_valid),
        .class_i(class_i), .scores_i(scores_i),
        .map_valid_o(map_valid_o), .final_map_o(final_map)
    );
    always #5 clk=~clk;

    task check_class;
        input [2:0] c;
        input [15:0] expected;
        begin
            @(negedge clk); class_i=c; map_valid=1; class_valid=0;
            @(negedge clk); map_valid=0; class_valid=1;
            @(negedge clk); class_valid=0;
            @(posedge clk);
            #1;
            if (!map_valid_o || final_map !== expected)
                $fatal(1, "class=%0d expected map=%h got=%h valid=%b", c, expected, final_map, map_valid_o);
        end
    endtask

    initial begin
        repeat(2) @(posedge clk); reset=0;
        check_class(3'd0, 16'hfff7);
        check_class(3'd2, 16'hffe3);
        check_class(3'd3, 16'hffc1);
        check_class(3'd4, 16'hff80);
        $display("PASS: QNN class policy expands tone/sweep/barrage exclusion map");
        $finish;
    end
endmodule
