`timescale 1ns/1ps
module tb_afh_full_top;
    reg clk=0, reset=1, iq_valid_i=0, hop_request_i=0;
    reg signed [15:0] iq_i_i=0, iq_q_i=0;
    wire iq_ready_o, system_busy_o, fft_valid_o, qnn_busy_o, qnn_done_o;
    wire dropped_frame_o, map_update_valid_o, analysis_overrun_o, hop_valid_o;
    wire [7:0] fft_bin_index_o; wire [3:0] hop_channel_o; wire [15:0] active_map_o;
    integer sample_index, fft_count; reg saw_map_update, saw_qnn_done;
    afh_full_top dut(.clk(clk),.reset(reset),.use_generator_i(1'b0),.generator_enable_i(1'b0),
        .iq_valid_i(iq_valid_i),.iq_ready_o(iq_ready_o),.iq_i_i(iq_i_i),.iq_q_i(iq_q_i),
        .seed_valid_i(1'b0),.seed_i(16'h1ace),.hop_request_i(hop_request_i),
        .system_busy_o(system_busy_o),.fft_valid_o(fft_valid_o),.fft_re_o(),.fft_im_o(),
        .fft_bin_index_o(fft_bin_index_o),.feature_valid_o(),.feature_o(),
        .qnn_busy_o(qnn_busy_o),.qnn_done_o(qnn_done_o),.class_o(),.scores_o(),
        .latency_cycles_o(),.dropped_frame_o(dropped_frame_o),
        .map_update_valid_o(map_update_valid_o),.candidate_map_o(),.noise_floor_o(),
        .analysis_overrun_o(analysis_overrun_o),.hop_valid_o(hop_valid_o),
        .hop_channel_o(hop_channel_o),.active_map_o(active_map_o),.active_count_o(),
        .hopset_empty_o(),.hopset_degraded_o());
    always #5 clk=~clk;
    always @(posedge clk) begin
        if(reset) begin fft_count<=0; saw_map_update<=0; saw_qnn_done<=0; end else begin
            if(fft_valid_o) begin if(fft_bin_index_o!==fft_count[7:0])
                $fatal(1,"FFT order expected=%0d got=%0d",fft_count,fft_bin_index_o);
                fft_count<=fft_count+1; end
            if(map_update_valid_o) saw_map_update<=1; if(qnn_done_o) saw_qnn_done<=1;
            if(dropped_frame_o) $fatal(1,"full top dropped a frame");
            if(analysis_overrun_o) $fatal(1,"channel analysis overrun"); end end
    initial begin
        repeat(3) @(posedge clk); @(negedge clk); reset=0;
        for(sample_index=0;sample_index<256;sample_index=sample_index+1) begin
            while(!iq_ready_o) @(negedge clk); iq_i_i=16'sd512; iq_q_i=0; iq_valid_i=1;
            @(negedge clk); end
        iq_valid_i=0; iq_i_i=0; repeat(4) @(posedge clk); #1;
        if(!system_busy_o||iq_ready_o) $fatal(1,"input not backpressured");
        while(!saw_qnn_done) @(posedge clk); #1;
        if(fft_count!=256||!saw_map_update) $fatal(1,"completion fft=%0d map=%0d",fft_count,saw_map_update);
        if(!iq_ready_o||system_busy_o||qnn_busy_o) $fatal(1,"input did not reopen");
        @(negedge clk); hop_request_i=1; @(negedge clk); hop_request_i=0; #1;
        if(!hop_valid_o||!active_map_o[hop_channel_o]) $fatal(1,"invalid hop");
        $display("PASS: I/Q-to-FFT-to-QNN/hopset pipeline and backpressure verified"); $finish;
    end
endmodule
