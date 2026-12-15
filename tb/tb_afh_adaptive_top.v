`timescale 1ns/1ps

module tb_afh_adaptive_top;
    reg clk = 0;
    reg reset;
    reg fft_valid_i;
    reg signed [15:0] fft_re_i;
    reg signed [15:0] fft_im_i;
    reg hop_request_i;
    wire map_update_valid_o;
    wire signed [7:0] noise_floor_o;
    wire hop_valid_o;
    wire [3:0] hop_channel_o;
    wire [15:0] active_map_o;
    wire [4:0] active_count_o;
    wire analysis_overrun_o;
    integer bin_number;

    afh_adaptive_top dut (
        .clk(clk), .reset(reset),
        .fft_valid_i(fft_valid_i), .fft_re_i(fft_re_i), .fft_im_i(fft_im_i),
        .seed_valid_i(1'b0), .seed_i(16'h1357),
        .hop_request_i(hop_request_i),
        .feature_valid_o(), .feature_o(), .frame_valid_o(), .frame_o(),
        .qnn_busy_o(), .qnn_done_o(), .class_o(), .scores_o(),
        .latency_cycles_o(), .dropped_frame_o(),
        .map_update_valid_o(map_update_valid_o), .candidate_map_o(),
        .noise_floor_o(noise_floor_o), .channel_levels_o(),
        .analysis_overrun_o(analysis_overrun_o),
        .hop_valid_o(hop_valid_o), .hop_channel_o(hop_channel_o),
        .active_map_o(active_map_o), .active_count_o(active_count_o),
        .hopset_empty_o(), .hopset_degraded_o()
    );

    always #5 clk = ~clk;

    initial begin
        reset = 1;
        fft_valid_i = 0;
        fft_re_i = 0;
        fft_im_i = 0;
        hop_request_i = 0;
        repeat (3) @(posedge clk);
        reset = 0;

        // power=256, log2=8, feature=(8-16)*4=-32 for every FFT bin.
        for (bin_number = 0; bin_number < 256; bin_number = bin_number + 1) begin
            @(negedge clk);
            fft_valid_i = 1;
            fft_re_i = 16;
            fft_im_i = 0;
        end
        @(negedge clk);
        fft_valid_i = 0;
        fft_re_i = 0;

        while (!map_update_valid_o) @(posedge clk);
        @(posedge clk);
        #1;
        if (noise_floor_o !== -32 || active_map_o !== 16'hffff ||
            active_count_o !== 16 || analysis_overrun_o)
            $fatal(1, "post-FFT feature-to-hopset connection");

        @(negedge clk); hop_request_i = 1;
        @(negedge clk); hop_request_i = 0;
        #1;
        if (!hop_valid_o || !active_map_o[hop_channel_o])
            $fatal(1, "adaptive top did not emit a valid hop");

        $display("PASS: FFT feature stream automatically updated hopset and emitted a hop");
        $finish;
    end
endmodule
