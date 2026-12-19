`timescale 1ns/1ps

// End-to-end regression with one real synthetic I/Q frame per AFH5 class.
// The vectors are exported from the validation dataset by export_rtl_qnn.py.
module tb_afh_full_top;
    localparam SAMPLE_COUNT = 256;
    localparam TEST_COUNT = 5;

    reg clk = 0;
    reg reset = 1;
    reg iq_valid_i = 0;
    reg hop_request_i = 0;
    reg signed [15:0] iq_i_i = 0;
    reg signed [15:0] iq_q_i = 0;

    wire iq_ready_o;
    wire system_busy_o;
    wire fft_valid_o;
    wire qnn_busy_o;
    wire qnn_done_o;
    wire dropped_frame_o;
    wire map_update_valid_o;
    wire analysis_overrun_o;
    wire hop_valid_o;
    wire [7:0] fft_bin_index_o;
    wire [2:0] class_o;
    wire [3:0] hop_channel_o;
    wire [15:0] active_map_o;

    reg signed [15:0] test_iq_i [0:TEST_COUNT*SAMPLE_COUNT-1];
    reg signed [15:0] test_iq_q [0:TEST_COUNT*SAMPLE_COUNT-1];
    reg [7:0] expected_classes [0:TEST_COUNT-1];

    integer test_index;
    integer sample_index;
    integer flat_index;
    integer fft_count;
    integer map_update_count;
    integer q_nonzero_count;
    integer changing_sample_count;

    afh_full_top dut (
        .clk(clk), .reset(reset),
        .use_generator_i(1'b0), .generator_enable_i(1'b0),
        .iq_valid_i(iq_valid_i), .iq_ready_o(iq_ready_o),
        .iq_i_i(iq_i_i), .iq_q_i(iq_q_i),
        .seed_valid_i(1'b0), .seed_i(16'h1ace),
        .hop_request_i(hop_request_i),
        .system_busy_o(system_busy_o),
        .fft_valid_o(fft_valid_o), .fft_re_o(), .fft_im_o(),
        .fft_bin_index_o(fft_bin_index_o),
        .feature_valid_o(), .feature_o(),
        .qnn_busy_o(qnn_busy_o), .qnn_done_o(qnn_done_o),
        .class_o(class_o), .scores_o(), .latency_cycles_o(),
        .dropped_frame_o(dropped_frame_o),
        .map_update_valid_o(map_update_valid_o),
        .candidate_map_o(), .noise_floor_o(),
        .analysis_overrun_o(analysis_overrun_o),
        .hop_valid_o(hop_valid_o), .hop_channel_o(hop_channel_o),
        .active_map_o(active_map_o), .active_count_o(),
        .hopset_empty_o(), .hopset_degraded_o()
    );

    always #5 clk = ~clk;

    // Check FFT output order and all error flags continuously.
    always @(posedge clk) begin
        if (reset) begin
            fft_count <= 0;
            map_update_count <= 0;
        end else begin
            if (fft_valid_o) begin
                if (fft_bin_index_o !== (fft_count % SAMPLE_COUNT))
                    $fatal(1, "FFT order expected=%0d got=%0d",
                           fft_count % SAMPLE_COUNT, fft_bin_index_o);
                fft_count <= fft_count + 1;
            end
            if (map_update_valid_o)
                map_update_count <= map_update_count + 1;
            if (dropped_frame_o)
                $fatal(1, "full top dropped a frame");
            if (analysis_overrun_o)
                $fatal(1, "channel analysis overrun");
        end
    end

    task send_iq_frame;
        input integer frame_number;
        begin
            q_nonzero_count = 0;
            changing_sample_count = 0;
            for (sample_index = 0; sample_index < SAMPLE_COUNT;
                 sample_index = sample_index + 1) begin
                flat_index = frame_number*SAMPLE_COUNT + sample_index;
                while (!iq_ready_o) @(negedge clk);
                iq_i_i = test_iq_i[flat_index];
                iq_q_i = test_iq_q[flat_index];
                iq_valid_i = 1'b1;
                if (test_iq_q[flat_index] != 0)
                    q_nonzero_count = q_nonzero_count + 1;
                if (sample_index > 0 &&
                    ((test_iq_i[flat_index] != test_iq_i[flat_index-1]) ||
                     (test_iq_q[flat_index] != test_iq_q[flat_index-1])))
                    changing_sample_count = changing_sample_count + 1;
                @(negedge clk);
            end
            iq_valid_i = 1'b0;
            iq_i_i = 0;
            iq_q_i = 0;

            if (q_nonzero_count == 0 || changing_sample_count == 0)
                $fatal(1, "frame %0d is not a varying complex I/Q waveform",
                       frame_number);
            repeat (2) @(posedge clk);
            #1;
            if (!system_busy_o || iq_ready_o)
                $fatal(1, "frame %0d did not apply backpressure", frame_number);
        end
    endtask

    task request_valid_hop;
        begin
            @(negedge clk);
            hop_request_i = 1'b1;
            @(negedge clk);
            hop_request_i = 1'b0;
            #1;
            if (!hop_valid_o || !active_map_o[hop_channel_o])
                $fatal(1, "invalid hop after I/Q frame");
        end
    endtask

    initial begin
        $readmemh("rtl/weights/afh5_test_iq_i.mem", test_iq_i);
        $readmemh("rtl/weights/afh5_test_iq_q.mem", test_iq_q);
        $readmemh("rtl/weights/afh5_test_classes.mem", expected_classes);

        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 0;

        for (test_index = 0; test_index < TEST_COUNT;
             test_index = test_index + 1) begin
            send_iq_frame(test_index);
            while (!qnn_done_o) @(posedge clk);
            #1;
            if (class_o !== expected_classes[test_index][2:0])
                $fatal(1, "I/Q frame %0d expected class=%0d got=%0d",
                       test_index, expected_classes[test_index], class_o);
            if (fft_count !== (test_index+1)*SAMPLE_COUNT)
                $fatal(1, "I/Q frame %0d produced %0d total FFT bins",
                       test_index, fft_count);
            if (map_update_count < test_index+1)
                $fatal(1, "I/Q frame %0d did not update channel map", test_index);

            while (!iq_ready_o) @(posedge clk);
            #1;
            if (system_busy_o || qnn_busy_o)
                $fatal(1, "input did not reopen after frame %0d", test_index);
            request_valid_hop();
            $display("PASS I/Q scenario %0d class=%0d fft_bins=256",
                     test_index, class_o);
        end

        if (fft_count !== TEST_COUNT*SAMPLE_COUNT ||
            map_update_count !== TEST_COUNT)
            $fatal(1, "end-to-end totals fft=%0d map=%0d",
                   fft_count, map_update_count);
        $display("PASS: 5 complex I/Q classes traversed FFT, QNN, channel map and hopset");
        $finish;
    end
endmodule
