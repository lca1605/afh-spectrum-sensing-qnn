`timescale 1ns/1ps

module tb_iq_frontend;
    reg clk, reset;
    reg use_generator_i, generator_enable_i;
    reg iq_valid_i;
    wire iq_ready_o;
    reg signed [15:0] iq_i_i, iq_q_i;
    wire fft_valid_o;
    reg fft_ready_i;
    wire signed [15:0] fft_i_o, fft_q_o;
    wire fft_frame_start_o, fft_frame_last_o;
    wire [2:0] fft_sample_index_o;

    integer expected_i [0:7];
    integer expected_q [0:7];
    integer external_i [0:2];
    integer external_q [0:2];
    integer generator_seen, external_seen;
    integer test_mode, position, before_stall, k;
    reg signed [15:0] held_i, held_q;
    reg held_start, held_last;
    reg [2:0] held_index;

    iq_frontend_top #(.FRAME_SAMPLES(8), .INDEX_WIDTH(3)) dut (
        .clk(clk), .reset(reset),
        .use_generator_i(use_generator_i),
        .generator_enable_i(generator_enable_i),
        .iq_valid_i(iq_valid_i), .iq_ready_o(iq_ready_o),
        .iq_i_i(iq_i_i), .iq_q_i(iq_q_i),
        .fft_valid_o(fft_valid_o), .fft_ready_i(fft_ready_i),
        .fft_i_o(fft_i_o), .fft_q_o(fft_q_o),
        .fft_frame_start_o(fft_frame_start_o),
        .fft_frame_last_o(fft_frame_last_o),
        .fft_sample_index_o(fft_sample_index_o)
    );

    initial begin clk = 0; forever #5 clk = ~clk; end

    always @(posedge clk) begin
        if (!reset && fft_valid_o && fft_ready_i) begin
            if (test_mode == 1) begin
                position = generator_seen % 8;
                if (($signed(fft_i_o) !== expected_i[position]) ||
                    ($signed(fft_q_o) !== expected_q[position]) ||
                    (fft_sample_index_o !== position) ||
                    (fft_frame_start_o !== (position == 0)) ||
                    (fft_frame_last_o !== (position == 7))) begin
                    $display("FAIL generator sample %0d: I=%0d Q=%0d index=%0d start=%0b last=%0b",
                             generator_seen, $signed(fft_i_o), $signed(fft_q_o),
                             fft_sample_index_o, fft_frame_start_o, fft_frame_last_o);
                    $fatal(1);
                end
                generator_seen = generator_seen + 1;
            end else if (test_mode == 2) begin
                if (($signed(fft_i_o) !== external_i[external_seen]) ||
                    ($signed(fft_q_o) !== external_q[external_seen]) ||
                    (fft_sample_index_o !== external_seen) ||
                    (fft_frame_start_o !== (external_seen == 0)) ||
                    fft_frame_last_o) begin
                    $display("FAIL external sample %0d", external_seen);
                    $fatal(1);
                end
                external_seen = external_seen + 1;
            end
        end
    end

    initial begin
        expected_i[0]=1000;  expected_q[0]=0;
        expected_i[1]=707;   expected_q[1]=707;
        expected_i[2]=0;     expected_q[2]=1000;
        expected_i[3]=-707;  expected_q[3]=707;
        expected_i[4]=-1000; expected_q[4]=0;
        expected_i[5]=-707;  expected_q[5]=-707;
        expected_i[6]=0;     expected_q[6]=-1000;
        expected_i[7]=707;   expected_q[7]=-707;
        external_i[0]=11;  external_q[0]=-44;
        external_i[1]=-22; external_q[1]=55;
        external_i[2]=33;  external_q[2]=-66;

        reset=1; use_generator_i=1; generator_enable_i=0;
        iq_valid_i=0; iq_i_i=0; iq_q_i=0; fft_ready_i=1;
        generator_seen=0; external_seen=0; test_mode=0;
        repeat (2) @(posedge clk);
        @(negedge clk); reset=0; generator_enable_i=1; test_mode=1;

        // Accept four generated samples, then stall the FFT-side interface.
        while (generator_seen < 4) @(posedge clk);
        @(negedge clk);
        fft_ready_i=0;
        held_i=fft_i_o; held_q=fft_q_o;
        held_start=fft_frame_start_o; held_last=fft_frame_last_o;
        held_index=fft_sample_index_o; before_stall=generator_seen;
        repeat (3) begin
            @(posedge clk); #1;
            if (!fft_valid_o || (fft_i_o !== held_i) || (fft_q_o !== held_q) ||
                (fft_frame_start_o !== held_start) ||
                (fft_frame_last_o !== held_last) ||
                (fft_sample_index_o !== held_index)) begin
                $display("FAIL: I/Q output changed while fft_ready_i=0");
                $fatal(1);
            end
        end
        if (generator_seen !== before_stall) begin
            $display("FAIL: sample was consumed during stall");
            $fatal(1);
        end
        @(negedge clk); fft_ready_i=1;

        // Two complete generated frames = 16 accepted samples.
        while (generator_seen < 16) @(posedge clk);
        @(negedge clk); generator_enable_i=0; test_mode=0; reset=1;
        repeat (2) @(posedge clk);

        // Switch to the real external I/Q pins and send three known samples.
        @(negedge clk); reset=0; use_generator_i=0; test_mode=2;
        for (k=0; k<3; k=k+1) begin
            @(negedge clk);
            if (!iq_ready_o) begin
                $display("FAIL: external I/Q input was not ready");
                $fatal(1);
            end
            iq_valid_i=1; iq_i_i=external_i[k]; iq_q_i=external_q[k];
        end
        @(negedge clk); iq_valid_i=0; iq_i_i=0; iq_q_i=0;
        while (external_seen < 3) @(posedge clk);
        @(negedge clk);

        $display("PASS: I/Q generator, 8-sample framing, stall and external input verified");
        $finish;
    end
endmodule
