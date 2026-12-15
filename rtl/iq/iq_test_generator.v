`timescale 1ns/1ps

// Nguồn I/Q xác định gồm 8 điểm trên một vòng tròn, dùng cho mô phỏng/bring-up.
module iq_test_generator #(
    parameter SAMPLE_WIDTH = 16,
    parameter AMPLITUDE    = 1000,
    parameter DIAGONAL     = 707
) (
    input  wire                           clk,
    input  wire                           reset,
    input  wire                           enable_i,
    input  wire                           ready_i,
    output wire                           valid_o,
    output reg signed [SAMPLE_WIDTH-1:0]  i_o,
    output reg signed [SAMPLE_WIDTH-1:0]  q_o
);
    // Chỉ số pha chọn một trong 8 cặp I/Q cố định.
    reg [2:0] phase_index;

    assign valid_o = enable_i;

    // Bảng tra một chu kỳ sin/cos rời rạc, không cần ROM ngoài.
    always @* begin
        i_o = 0;
        q_o = 0;
        case (phase_index)
            3'd0: begin i_o =  AMPLITUDE; q_o = 0;          end
            3'd1: begin i_o =  DIAGONAL;  q_o = DIAGONAL;   end
            3'd2: begin i_o =  0;         q_o = AMPLITUDE;  end
            3'd3: begin i_o = -DIAGONAL;  q_o = DIAGONAL;   end
            3'd4: begin i_o = -AMPLITUDE; q_o = 0;          end
            3'd5: begin i_o = -DIAGONAL;  q_o = -DIAGONAL;  end
            3'd6: begin i_o =  0;         q_o = -AMPLITUDE; end
            3'd7: begin i_o =  DIAGONAL;  q_o = -DIAGONAL;  end
        endcase
    end

    // Pha chỉ tiến khi downstream chấp nhận mẫu hiện tại.
    always @(posedge clk) begin
        if (reset) begin
            phase_index <= 3'd0;
        end else if (enable_i && ready_i) begin
            phase_index <= phase_index + 3'd1;
        end
    end
endmodule
