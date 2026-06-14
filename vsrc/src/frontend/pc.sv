`ifndef FRONTEND_PC_SV
`define FRONTEND_PC_SV

`include "include/common.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/pipeline_com.sv"

module pc (
    input logic clk_i,
    input logic rst_i,
    pipeline_com.src pc_o
);

  common::addr_t pc_d, pc_q;
  core_common_pkg::br_packet_t ctrl_packet;

  assign ctrl_packet = core_common_pkg::br_packet_t'(pc_o.ctrl_data);
  assign pc_o.valid = 1'b1;
  assign pc_o.data = pc_q;

  always_ff @(posedge clk_i) begin : pc_reg_driver
    pc_q <= pc_d;
  end : pc_reg_driver

  always_comb begin : next_pc
    if (rst_i) pc_d = common::PCINIT;
    else if (pc_o.ctrl) pc_d = ctrl_packet.target;
    else if (!pc_o.consume) pc_d = pc_q;  // hold pc
    else pc_d = pc_q + 4;
  end : next_pc

  // Log
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log(
        "pc", $sformatf(
        "rst_i=%0b ack=%0b curr_pc=%016h next_pc=%016h\n", rst_i, pc_o.consume, pc_q, pc_d));
  end

endmodule

`endif
