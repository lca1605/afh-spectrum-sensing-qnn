`timescale 1ns/1ps
module tb_qnn_frontend;
    localparam FEATURE_COUNT=8, FRAME_WIDTH=64;
    reg clk, reset, valid_i;
    reg signed [15:0] fft_re_i, fft_im_i;
    wire feature_valid_o, frame_valid_o;
    wire signed [7:0] feature_o;
    wire [FRAME_WIDTH-1:0] frame_o;
    reg [FRAME_WIDTH-1:0] expected_frame;
    integer re_values [0:7];
    integer expected_features [0:7];
    integer i, frame_seen;

    qnn_frontend_top #(.FEATURE_COUNT(FEATURE_COUNT), .SCALE_NUM(8)) dut (
        .clk(clk), .reset(reset), .valid_i(valid_i),
        .fft_re_i(fft_re_i), .fft_im_i(fft_im_i),
        .feature_valid_o(feature_valid_o), .feature_o(feature_o),
        .frame_valid_o(frame_valid_o), .frame_o(frame_o));
    initial begin clk=0; forever #5 clk=~clk; end

    always @(posedge clk) begin
        #1;
        if (frame_valid_o) begin
            frame_seen=frame_seen+1;
            if (frame_o !== expected_frame) begin
                $display("FAIL: integrated frame expected %h, got %h", expected_frame, frame_o); $fatal(1);
            end
        end
    end

    task send_bin; input integer re_value;
        begin @(negedge clk); valid_i=1; fft_re_i=re_value; fft_im_i=0; end
    endtask
    task send_gap;
        begin @(negedge clk); valid_i=0; fft_re_i=0; fft_im_i=0; end
    endtask

    initial begin
        re_values[0]=1;   expected_features[0]=-128;
        re_values[1]=2;   expected_features[1]=-112;
        re_values[2]=4;   expected_features[2]=-96;
        re_values[3]=8;   expected_features[3]=-80;
        re_values[4]=16;  expected_features[4]=-64;
        re_values[5]=32;  expected_features[5]=-48;
        re_values[6]=64;  expected_features[6]=-32;
        re_values[7]=128; expected_features[7]=-16;
        expected_frame=0;
        for (i=0; i<FEATURE_COUNT; i=i+1) expected_frame[i*8 +: 8]=expected_features[i];

        reset=1; valid_i=0; fft_re_i=0; fft_im_i=0; frame_seen=0;
        repeat (2) @(posedge clk); @(negedge clk); reset=0;
        for (i=0; i<FEATURE_COUNT; i=i+1) begin
            send_bin(re_values[i]);
            if ((i==2) || (i==5)) send_gap();
        end
        send_gap(); repeat (6) @(posedge clk); #1;
        if (frame_seen !== 1) begin
            $display("FAIL: expected exactly 1 integrated frame, got %0d", frame_seen); $fatal(1);
        end
        $display("PASS: 8 FFT bins with gaps produced the expected packed QNN frame");
        $finish;
    end
endmodule
