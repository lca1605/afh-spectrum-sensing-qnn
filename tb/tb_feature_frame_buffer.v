`timescale 1ns/1ps
module tb_feature_frame_buffer;
    localparam FEATURE_WIDTH=8, FEATURE_COUNT=8, FRAME_WIDTH=64;
    reg clk, reset, valid_i;
    reg signed [7:0] feature_i;
    wire frame_valid_o;
    wire [FRAME_WIDTH-1:0] frame_o;
    reg [FRAME_WIDTH-1:0] expected_frame [0:1];
    integer frame_seen, i;

    feature_frame_buffer #(.FEATURE_WIDTH(FEATURE_WIDTH), .FEATURE_COUNT(FEATURE_COUNT)) dut (
        .clk(clk), .reset(reset), .valid_i(valid_i), .feature_i(feature_i),
        .frame_valid_o(frame_valid_o), .frame_o(frame_o));
    initial begin clk=0; forever #5 clk=~clk; end

    always @(posedge clk) begin
        #1;
        if (frame_valid_o) begin
            if ((frame_seen > 1) || (frame_o !== expected_frame[frame_seen])) begin
                $display("FAIL: frame %0d expected %h, got %h", frame_seen, expected_frame[frame_seen], frame_o);
                $fatal(1);
            end
            frame_seen = frame_seen + 1;
        end
    end

    task send_feature; input integer value;
        begin @(negedge clk); valid_i=1; feature_i=value; end
    endtask
    task send_gap;
        begin @(negedge clk); valid_i=0; feature_i=0; end
    endtask

    initial begin
        expected_frame[0]=0; expected_frame[1]=0;
        for (i=0; i<FEATURE_COUNT; i=i+1) begin
            expected_frame[0][i*8 +: 8] = -8+i;
            expected_frame[1][i*8 +: 8] = 10+i;
        end
        reset=1; valid_i=0; feature_i=0; frame_seen=0;
        repeat (2) @(posedge clk);
        @(negedge clk); reset=0;

        // Frame 0 has bubbles: invalid clocks must not consume slots.
        for (i=0; i<FEATURE_COUNT; i=i+1) begin
            send_feature(-8+i);
            if ((i==1) || (i==4)) send_gap();
        end
        // Frame 1 is fully back-to-back: one feature per clock.
        for (i=0; i<FEATURE_COUNT; i=i+1) send_feature(10+i);

        send_gap(); repeat (2) @(posedge clk); #1;
        if (frame_seen !== 2) begin
            $display("FAIL: expected 2 frames, got %0d", frame_seen); $fatal(1);
        end
        $display("PASS: frame buffer preserved order, ignored gaps and emitted 2 frames");
        $finish;
    end
endmodule
