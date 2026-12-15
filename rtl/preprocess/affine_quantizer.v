`timescale 1ns/1ps

// Ánh xạ log-power sang INT8: saturate(((x-offset)*scale)>>shift).
module affine_quantizer #(
    parameter IN_WIDTH     = 6,
    parameter OUT_WIDTH    = 8,
    parameter INPUT_OFFSET = 16,
    parameter SCALE_NUM    = 8,
    parameter SCALE_SHIFT  = 0
) (
    input  wire                       clk,
    input  wire                       reset,
    input  wire                       valid_i,
    input  wire [IN_WIDTH-1:0]        value_i,
    output reg                        valid_o,
    output reg signed [OUT_WIDTH-1:0] value_o
);

    // Biên biểu diễn của số signed OUT_WIDTH bit.
    localparam integer MAX_VALUE = (1 << (OUT_WIDTH - 1)) - 1;
    localparam integer MIN_VALUE = -(1 << (OUT_WIDTH - 1));

    // Biến tạm integer giúp biểu thức scale dễ đọc và đủ độ rộng.
    integer centered_value;
    integer scaled_value;
    integer shifted_value;

    // Tính affine rồi saturation; valid đi cùng dữ liệu qua một thanh ghi.
    always @(posedge clk) begin
        if (reset) begin
            valid_o <= 1'b0;
            value_o <= {OUT_WIDTH{1'b0}};
        end else begin
            valid_o <= valid_i;
            if (valid_i) begin
                centered_value = value_i - INPUT_OFFSET;
                scaled_value   = centered_value * SCALE_NUM;
                shifted_value  = scaled_value >>> SCALE_SHIFT;

                if (shifted_value > MAX_VALUE)
                    value_o <= MAX_VALUE;
                else if (shifted_value < MIN_VALUE)
                    value_o <= MIN_VALUE;
                else
                    value_o <= shifted_value[OUT_WIDTH-1:0];
            end
        end
    end

endmodule
