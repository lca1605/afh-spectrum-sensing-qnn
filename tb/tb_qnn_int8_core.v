`timescale 1ns/1ps
module tb_qnn_int8_core;
    localparam FEATURE_COUNT = 256;
    localparam TEST_COUNT = 5;
    reg clk, reset, frame_valid_i;
    reg [FEATURE_COUNT*8-1:0] frame_i;
    wire busy_o, done_o;
    wire [2:0] class_o;
    wire [39:0] scores_o;
    wire [31:0] latency_cycles_o;
    reg signed [7:0] test_features [0:TEST_COUNT*FEATURE_COUNT-1];
    reg [7:0] expected_classes [0:TEST_COUNT-1];
    reg signed [7:0] expected_scores [0:TEST_COUNT*5-1];
    integer test_index, feature_index, score_index;

    qnn_int8_core dut (
        .clk(clk), .reset(reset),
        .frame_valid_i(frame_valid_i), .frame_i(frame_i),
        .busy_o(busy_o), .done_o(done_o), .class_o(class_o),
        .scores_o(scores_o), .latency_cycles_o(latency_cycles_o)
    );

    initial begin clk=0; forever #5 clk=~clk; end

    initial begin
        $readmemh("rtl/weights/afh5_test_features.mem", test_features);
        $readmemh("rtl/weights/afh5_test_classes.mem", expected_classes);
        $readmemh("rtl/weights/afh5_test_scores.mem", expected_scores);
        reset=1; frame_valid_i=0; frame_i=0;
        repeat (3) @(posedge clk);
        @(negedge clk); reset=0;

        for (test_index=0; test_index<TEST_COUNT; test_index=test_index+1) begin
            while (busy_o) @(posedge clk);
            @(negedge clk);
            for (feature_index=0; feature_index<FEATURE_COUNT; feature_index=feature_index+1)
                frame_i[feature_index*8 +: 8] = test_features[test_index*FEATURE_COUNT+feature_index];
            frame_valid_i=1;
            @(negedge clk); frame_valid_i=0;
            while (!done_o) @(posedge clk);
            #1;
            if (class_o !== expected_classes[test_index][2:0]) begin
                $display("FAIL sample %0d: class expected %0d got %0d", test_index,
                         expected_classes[test_index], class_o);
                $fatal(1);
            end
            for (score_index=0; score_index<5; score_index=score_index+1) begin
                if ($signed(scores_o[score_index*8 +: 8]) !==
                    $signed(expected_scores[test_index*5+score_index])) begin
                    $display("FAIL sample %0d score %0d: expected %0d got %0d", test_index,
                             score_index, $signed(expected_scores[test_index*5+score_index]),
                             $signed(scores_o[score_index*8 +: 8]));
                    $fatal(1);
                end
            end
            if (latency_cycles_o !== 53504) begin
                $display("FAIL sample %0d: expected 53504 cycles got %0d",
                         test_index, latency_cycles_o);
                $fatal(1);
            end
            $display("PASS sample %0d class=%0d scores=%0d,%0d,%0d,%0d,%0d cycles=%0d",
                     test_index, class_o,
                     $signed(scores_o[7:0]), $signed(scores_o[15:8]),
                     $signed(scores_o[23:16]), $signed(scores_o[31:24]),
                     $signed(scores_o[39:32]), latency_cycles_o);
            @(negedge clk);
        end
        $display("PASS: RTL INT8 QNN matched Python for all 5 AFH classes");
        $finish;
    end
endmodule
