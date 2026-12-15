`timescale 1ns/1ps
module tb_fft256_fixed;
    reg clk=0, reset=1, valid_i=0;
    reg signed [15:0] i_i=0, q_i=0;
    wire ready_o, valid_o, busy_o;
    wire signed [15:0] re_o, im_o;
    wire [7:0] bin_index_o;
    integer n, output_count, peak_index, peak_magnitude, other_magnitude, magnitude;
    real angle;
    fft256_fixed dut(.clk(clk),.reset(reset),.valid_i(valid_i),.ready_o(ready_o),
        .i_i(i_i),.q_i(q_i),.valid_o(valid_o),.re_o(re_o),.im_o(im_o),
        .bin_index_o(bin_index_o),.busy_o(busy_o));
    always #5 clk=~clk;
    task send_dc_frame; input integer amplitude; begin
        @(negedge clk);
        for(n=0;n<256;n=n+1) begin while(!ready_o) @(negedge clk);
            i_i=amplitude; q_i=0; valid_i=1; @(negedge clk); end
        valid_i=0; i_i=0; end endtask
    task send_tone_frame; input integer tone_bin; input integer amplitude; begin
        @(negedge clk);
        for(n=0;n<256;n=n+1) begin while(!ready_o) @(negedge clk);
            angle=6.283185307179586*tone_bin*n/256.0;
            i_i=$rtoi(amplitude*$cos(angle)); q_i=$rtoi(amplitude*$sin(angle));
            valid_i=1; @(negedge clk); end
        valid_i=0; i_i=0; q_i=0; end endtask
    initial begin
        repeat(3) @(posedge clk); @(negedge clk); reset=0;
        send_dc_frame(64); output_count=0;
        while(output_count<256) begin @(posedge clk); #1; if(valid_o) begin
            if(bin_index_o==0) begin if(re_o<16383||re_o>16384||im_o!=0)
                $fatal(1,"DC bin mismatch re=%0d im=%0d",re_o,im_o); end
            else if(re_o!=0||im_o!=0) $fatal(1,"DC leakage bin=%0d",bin_index_o);
            output_count=output_count+1; end end
        send_tone_frame(7,64); output_count=0; peak_index=-1;
        peak_magnitude=0; other_magnitude=0;
        while(output_count<256) begin @(posedge clk); #1; if(valid_o) begin
            magnitude=(re_o<0?-re_o:re_o)+(im_o<0?-im_o:im_o);
            if(magnitude>peak_magnitude) begin peak_magnitude=magnitude; peak_index=bin_index_o; end
            if(bin_index_o!=7&&magnitude>other_magnitude) other_magnitude=magnitude;
            output_count=output_count+1; end end
        if(peak_index!=7||peak_magnitude<16000||other_magnitude>128)
            $fatal(1,"tone failed bin=%0d peak=%0d leakage=%0d",peak_index,peak_magnitude,other_magnitude);
        $display("PASS: FFT256 DC and complex-tone order/gain verified"); $finish;
    end
endmodule
