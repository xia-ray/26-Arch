`ifndef FRONTEND_PC_SV
`define FRONTEND_PC_SV

`ifdef VERILATOR
`include "include/common.sv"
`endif
`include "include/core/core_log_pkg.sv"

module pc (
    input logic clk_i,
    input logic rst_i,
    // control
    input logic ack_i,
    // status
    output common::addr_t curr_pc_o
);

  common::addr_t next_pc;

  always_ff @(posedge clk_i) begin : pc_driver
    if (rst_i) curr_pc_o <= common::PCINIT;
    else curr_pc_o <= next_pc;
  end

  always_comb begin : next_pc_driver
    if (ack_i) next_pc = curr_pc_o + 4;
    else next_pc = curr_pc_o;
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log(
        "pc", $sformatf(
        "rst_i=%0b ack_i=%0b curr_pc_o=%016h next_pc=%016h\n", rst_i, ack_i, curr_pc_o, next_pc));
  end

endmodule

`endif
