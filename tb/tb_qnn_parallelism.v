`timescale 1ns/1ps
module tb_qnn_parallelism;
    localparam FEATURE_COUNT = 256;
    reg clk, reset, frame_valid_i;
    reg [FEATURE_COUNT*8-1:0] frame_i;
    reg signed [7:0] test_features [0:5*FEATURE_COUNT-1];
    reg signed [7:0] expected_scores [0:24];
    reg [7:0] expected_class [0:4];
    wire serial_done, parallel_done;
    wire [2:0] serial_class, parallel_class;
    wire [39:0] serial_scores, parallel_scores;
    wire [31:0] serial_cycles, parallel_cycles;
    integer feature_index, score_index;

    qnn_int8_core #(.FC_LANES(1)) serial_core (
        .clk(clk), .reset(reset), .frame_valid_i(frame_valid_i), .frame_i(frame_i),
        .busy_o(), .done_o(serial_done), .class_o(serial_class),
        .scores_o(serial_scores), .latency_cycles_o(serial_cycles)
    );

    qnn_int8_core #(.FC_LANES(8)) parallel_core (
        .clk(clk), .reset(reset), .frame_valid_i(frame_valid_i), .frame_i(frame_i),
        .busy_o(), .done_o(parallel_done), .class_o(parallel_class),
        .scores_o(parallel_scores), .latency_cycles_o(parallel_cycles)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    initial begin
        $readmemh("rtl/weights/afh5_test_features.mem", test_features);
        $readmemh("rtl/weights/afh5_test_classes.mem", expected_class);
        $readmemh("rtl/weights/afh5_test_scores.mem", expected_scores);
        reset = 1'b1;
        frame_valid_i = 1'b0;
        frame_i = 0;
        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;
        for (feature_index = 0; feature_index < FEATURE_COUNT; feature_index = feature_index + 1)
            frame_i[feature_index*8 +: 8] = test_features[feature_index];
        frame_valid_i = 1'b1;
        @(negedge clk);
        frame_valid_i = 1'b0;

        while (!parallel_done) @(posedge clk);
        #1;
        if (parallel_cycles !== 17664 || parallel_class !== expected_class[0][2:0]) begin
            $display("FAIL: 8-lane core cycles=%0d class=%0d", parallel_cycles, parallel_class);
            $fatal(1);
        end
        for (score_index = 0; score_index < 5; score_index = score_index + 1)
            if ($signed(parallel_scores[score_index*8 +: 8]) !== $signed(expected_scores[score_index])) begin
                $display("FAIL: 8-lane score %0d mismatch", score_index);
                $fatal(1);
            end

        while (!serial_done) @(posedge clk);
        #1;
        if (serial_cycles !== 53504 || serial_class !== parallel_class ||
            serial_scores !== parallel_scores) begin
            $display("FAIL: serial/parallel mismatch serial_cycles=%0d parallel_cycles=%0d",
                     serial_cycles, parallel_cycles);
            $fatal(1);
        end
        $display("PASS: FC_LANES=8 is bit-exact and reduces latency %0d -> %0d clocks",
                 serial_cycles, parallel_cycles);
        $finish;
    end
endmodule
