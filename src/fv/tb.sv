`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 04/30/2026 04:12:45 PM
// Design Name: 
// Module Name: tb
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module tb();

  bit clk;
  bit rstn;

  xip_fpga dut(
    .CLK (clk ),
    .RSTN(rstn),
    .IO  (),
    .CSN (),
    .SCK ()
  );

  initial
    forever
      #10ns clk=!clk;

  initial begin
    #50ns rstn<='1;
    repeat(10000) @(posedge clk);
    $stop;
  end

endmodule
