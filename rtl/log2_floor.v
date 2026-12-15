`timescale 1ns/1ps

// Integer approximation of log2(x) using a leading-one detector.
// log2(0) is encoded as zero and zero_o is asserted.
// Throughput: one value per clock. Latency: one clock.
module log2_floor #(
    parameter IN_WIDTH  = 33,
    parameter OUT_WIDTH = 6
) (
    input  wire                 clk,
    input  wire                 reset,
    input  wire                 valid_i,
    input  wire [IN_WIDTH-1:0]  value_i,
    output reg                  valid_o,
    output reg                  zero_o,
    output reg  [OUT_WIDTH-1:0] log2_o
);

    function [OUT_WIDTH-1:0] leading_one_index;
        input [IN_WIDTH-1:0] value;
        integer index;
        begin
            leading_one_index = {OUT_WIDTH{1'b0}};
            for (index = 0; index < IN_WIDTH; index = index + 1) begin
                if (value[index])
                    leading_one_index = index;
            end
        end
    endfunction

    always @(posedge clk) begin
        if (reset) begin
            valid_o <= 1'b0;
            zero_o  <= 1'b0;
            log2_o  <= {OUT_WIDTH{1'b0}};
        end else begin
            valid_o <= valid_i;
            if (valid_i) begin
                zero_o <= (value_i == {IN_WIDTH{1'b0}});
                log2_o <= leading_one_index(value_i);
            end
        end
    end

endmodule
