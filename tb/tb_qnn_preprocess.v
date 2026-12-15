`timescale 1ns/1ps

module tb_qnn_preprocess;

    localparam SAMPLE_WIDTH = 16;
    localparam LATENCY      = 3;
    localparam VECTOR_COUNT = 5;

    reg clk;
    reg reset;
    reg valid_i;
    reg signed [SAMPLE_WIDTH-1:0] fft_re_i;
    reg signed [SAMPLE_WIDTH-1:0] fft_im_i;
    wire valid_o;
    wire signed [7:0] feature_o;

    integer re_vector [0:VECTOR_COUNT-1];
    integer im_vector [0:VECTOR_COUNT-1];
    integer expected  [0:VECTOR_COUNT-1];
    integer cycle;
    integer expected_index;

    qnn_preprocess_top dut (
        .clk(clk),
        .reset(reset),
        .valid_i(valid_i),
        .fft_re_i(fft_re_i),
        .fft_im_i(fft_im_i),
        .valid_o(valid_o),
        .feature_o(feature_o)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    initial begin
        // Expected q = saturate((floor(log2(Re^2+Im^2)) - 16) * 8).
        re_vector[0] = 3;       im_vector[0] = 4;       expected[0] = -96;
        re_vector[1] = 0;       im_vector[1] = 0;       expected[1] = -128;
        re_vector[2] = 100;     im_vector[2] = 0;       expected[2] = -24;
        re_vector[3] = -32768;  im_vector[3] = -32768;  expected[3] = 120;
        re_vector[4] = 32767;   im_vector[4] = 0;       expected[4] = 104;

        reset    = 1'b1;
        valid_i  = 1'b0;
        fft_re_i = 0;
        fft_im_i = 0;

        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        for (cycle = 0; cycle < VECTOR_COUNT + LATENCY - 1; cycle = cycle + 1) begin
            @(negedge clk);
            if (cycle < VECTOR_COUNT) begin
                valid_i  = 1'b1;
                fft_re_i = re_vector[cycle];
                fft_im_i = im_vector[cycle];
            end else begin
                valid_i  = 1'b0;
                fft_re_i = 0;
                fft_im_i = 0;
            end

            @(posedge clk);
            #1;
            if (cycle >= LATENCY - 1) begin
                expected_index = cycle - (LATENCY - 1);
                if (!valid_o) begin
                    $display("FAIL: valid_o missing for vector %0d", expected_index);
                    $fatal(1);
                end
                if ($signed(feature_o) !== expected[expected_index]) begin
                    $display("FAIL: vector %0d expected %0d, got %0d",
                             expected_index, expected[expected_index], $signed(feature_o));
                    $fatal(1);
                end
            end
        end

        @(negedge clk);
        valid_i = 1'b0;
        @(posedge clk);
        #1;
        if (valid_o) begin
            $display("FAIL: valid_o remained asserted after pipeline drained");
            $fatal(1);
        end

        $display("PASS: 5 back-to-back vectors, latency, log2 and INT8 saturation verified");
        $finish;
    end

endmodule
