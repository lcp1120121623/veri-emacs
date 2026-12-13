// blink.sv --- 1 Hz LED 闪烁示例（SystemVerilog）
`timescale 1ns / 1ps

module blink #(
    parameter int unsigned CLK_HZ    = 100_000_000,
    parameter int unsigned TOGGLE_HZ = 1
) (
    input  logic clk,
    input  logic rst_n,
    output logic led
);

  localparam int unsigned COUNT_MAX = CLK_HZ / (2 * TOGGLE_HZ);

  logic [31:0] count;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      count <= '0;
      led   <= 1'b0;
    end else if (count == COUNT_MAX - 1) begin
      count <= '0;
      led   <= ~led;
    end else begin
      count <= count + 1'b1;
    end
  end

endmodule
