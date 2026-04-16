`ifndef __REDIRECTION_SIGNAL_SV
`define __REDIRECTION_SIGNAL_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module redirection_signal(
  input logic clk,
  input logic rst,
  /* Data IO */
  input addr_t br_dst, trap_dst,
  output addr_t dst,
  /* Logic Control */
  input logic take_br, take_trap,
  output logic has_signal,
  input logic ack
);

addr_t din;
logic push;
always_comb begin: din_mux
  din = '0;
  push = 1'b0;
  if (take_trap) begin
    din = trap_dst;
    push = 1'b1;
  end else if (take_br) begin
    din = br_dst;
    push = 1'b1;
  end
end

signal_slot #(addr_t) rd_pc_signal (
  .clk        (clk),
  .rst        (rst),
  .din        (din),
  .dout       (dst),
  .push       (push),
  .has_signal (has_signal),
  .ack        (ack)
);

endmodule

`endif