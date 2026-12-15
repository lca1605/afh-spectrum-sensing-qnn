`timescale 1ns/1ps
module tb_feature_frame_buffer_256;
    localparam FEATURE_WIDTH = 8;
    localparam FEATURE_COUNT = 256;
    localparam FRAME_WIDTH = FEATURE_WIDTH * FEATURE_COUNT;

    reg clk, reset, valid_i;
    reg signed [FEATURE_WIDTH-1:0] feature_i;
    wire frame_valid_o;
    wire [FRAME_WIDTH-1:0] frame_o;
    reg [FRAME_WIDTH-1:0] expected_frame;
    integer feature_index;
    integer frame_seen;

    feature_frame_buffer dut (
        .clk(clk), .reset(reset), .valid_i(valid_i), .feature_i(feature_i),
        .frame_valid_o(frame_valid_o), .frame_o(frame_o)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    always @(posedge clk) begin
        #1;
        if (frame_valid_o) begin
            frame_seen = frame_seen + 1;
            if (frame_o !== expected_frame) begin
                $display("FAIL: 256-feature frame ordering/content mismatch");
                $fatal(1);
            end
        end
    end

    task send_feature;
        input integer value;
        begin
            @(negedge clk);
            valid_i = 1'b1;
            feature_i = value;
        end
    endtask

    task send_gap;
        begin
            @(negedge clk);
            valid_i = 1'b0;
            feature_i = 0;
        end
    endtask

    initial begin
        expected_frame = 0;
        for (feature_index = 0; feature_index < FEATURE_COUNT; feature_index = feature_index + 1)
            expected_frame[feature_index*8 +: 8] = feature_index - 128;

        reset = 1'b1;
        valid_i = 1'b0;
        feature_i = 0;
        frame_seen = 0;
        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        for (feature_index = 0; feature_index < FEATURE_COUNT; feature_index = feature_index + 1) begin
            send_feature(feature_index - 128);
            if ((feature_index == 31) || (feature_index == 127) || (feature_index == 200))
                send_gap();
        end

        send_gap();
        repeat (3) @(posedge clk);
        #1;
        if (frame_seen !== 1) begin
            $display("FAIL: expected one 256-feature frame, got %0d", frame_seen);
            $fatal(1);
        end
        $display("PASS: collected all 256 signed INT8 features in order and ignored valid gaps");
        $finish;
    end
endmodule
