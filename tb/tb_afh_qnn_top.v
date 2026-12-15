`timescale 1ns/1ps
module tb_afh_qnn_top;
    localparam FEATURE_COUNT = 256;
    localparam TEST_COUNT = 5;

    reg clk, reset, fft_valid_i;
    reg signed [15:0] fft_re_i, fft_im_i;
    wire feature_valid_o;
    wire signed [7:0] feature_o;
    wire frame_valid_o;
    wire [FEATURE_COUNT*8-1:0] frame_o;
    wire qnn_busy_o, qnn_done_o;
    wire [2:0] class_o;
    wire [39:0] scores_o;
    wire [31:0] latency_cycles_o;
    wire dropped_frame_o;

    reg signed [15:0] test_fft_re [0:TEST_COUNT*FEATURE_COUNT-1];
    reg signed [15:0] test_fft_im [0:TEST_COUNT*FEATURE_COUNT-1];
    reg [7:0] expected_classes [0:TEST_COUNT-1];
    reg signed [7:0] expected_scores [0:TEST_COUNT*5-1];
    integer test_index, bin_index, score_index;
    integer frame_count;

    afh_qnn_top dut (
        .clk(clk), .reset(reset), .fft_valid_i(fft_valid_i),
        .fft_re_i(fft_re_i), .fft_im_i(fft_im_i),
        .feature_valid_o(feature_valid_o), .feature_o(feature_o),
        .frame_valid_o(frame_valid_o), .frame_o(frame_o),
        .qnn_busy_o(qnn_busy_o), .qnn_done_o(qnn_done_o),
        .class_o(class_o), .scores_o(scores_o),
        .latency_cycles_o(latency_cycles_o), .dropped_frame_o(dropped_frame_o)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    always @(posedge clk) begin
        if (frame_valid_o)
            frame_count = frame_count + 1;
        if (dropped_frame_o) begin
            $display("FAIL: a frame was dropped during paced integration test");
            $fatal(1);
        end
    end

    initial begin
        $readmemh("rtl/weights/afh5_test_fft_re.mem", test_fft_re);
        $readmemh("rtl/weights/afh5_test_fft_im.mem", test_fft_im);
        $readmemh("rtl/weights/afh5_test_classes.mem", expected_classes);
        $readmemh("rtl/weights/afh5_test_scores.mem", expected_scores);
        reset = 1'b1;
        fft_valid_i = 1'b0;
        fft_re_i = 0;
        fft_im_i = 0;
        frame_count = 0;
        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        for (test_index = 0; test_index < TEST_COUNT; test_index = test_index + 1) begin
            while (qnn_busy_o) @(posedge clk);
            for (bin_index = 0; bin_index < FEATURE_COUNT; bin_index = bin_index + 1) begin
                @(negedge clk);
                fft_valid_i = 1'b1;
                fft_re_i = test_fft_re[test_index*FEATURE_COUNT+bin_index];
                fft_im_i = test_fft_im[test_index*FEATURE_COUNT+bin_index];
            end
            @(negedge clk);
            fft_valid_i = 1'b0;
            fft_re_i = 0;
            fft_im_i = 0;

            while (!qnn_done_o) @(posedge clk);
            #1;
            if (class_o !== expected_classes[test_index][2:0]) begin
                $display("FAIL sample %0d: class expected %0d got %0d", test_index,
                         expected_classes[test_index], class_o);
                $fatal(1);
            end
            for (score_index = 0; score_index < 5; score_index = score_index + 1) begin
                if ($signed(scores_o[score_index*8 +: 8]) !==
                    $signed(expected_scores[test_index*5+score_index])) begin
                    $display("FAIL sample %0d score %0d: expected %0d got %0d", test_index,
                             score_index, $signed(expected_scores[test_index*5+score_index]),
                             $signed(scores_o[score_index*8 +: 8]));
                    $fatal(1);
                end
            end
            $display("PASS full pipeline sample %0d class=%0d cycles=%0d",
                     test_index, class_o, latency_cycles_o);
            @(negedge clk);
        end

        if (frame_count !== TEST_COUNT) begin
            $display("FAIL: expected %0d complete frames, got %0d", TEST_COUNT, frame_count);
            $fatal(1);
        end
        $display("PASS: FFT-bin preprocessing, 256-feature framing and INT8 QNN matched Python");
        $finish;
    end
endmodule
