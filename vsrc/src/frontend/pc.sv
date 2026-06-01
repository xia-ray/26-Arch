`ifndef __FRONTEND_PC_SV
`define __FRONTEND_PC_SV

`ifdef VERILATOR
`include "include/common.sv"
`endif
`include "include/core/core_log_pkg.sv"

module pc (
  input logic clk, rst,
  // control
  input logic ack,
  // status
  output common::addr_t curr_pc
);

common::addr_t next_pc;

always_ff @(posedge clk) begin : pc_driver
  if (rst) curr_pc <= common::PCINIT;
  else curr_pc <= next_pc;
end
  
always_comb begin : next_pc_driver
  if (ack) next_pc = curr_pc + 4;
  else next_pc = curr_pc;
end

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("pc", $sformatf(
    "rst=%0b ack=%0b curr_pc=%016h next_pc=%016h\n",
    rst, ack, curr_pc, next_pc));
end

endmodule

`endif
