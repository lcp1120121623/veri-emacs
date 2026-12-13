// tb_blink.sv --- blink 的测试平台（iverilog / xsim 均可运行）
`timescale 1ns / 1ps

module tb_blink;

  logic clk   = 1'b0;
  logic rst_n = 1'b0;
  logic led;

  blink #(
      .CLK_HZ(8),
      .TOGGLE_HZ(1)
  ) dut (
      .clk  (clk),
      .rst_n(rst_n),
      .led  (led)
  );

  always #5 clk = ~clk;

  initial begin
    $dumpfile("tb_blink.vcd");
    $dumpvars(0, tb_blink);
    #20 rst_n = 1'b1;
    #400 $finish;
  end

endmodule
