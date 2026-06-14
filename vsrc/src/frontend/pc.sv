`ifndef FRONTEND_PC_SV
`define FRONTEND_PC_SV

`include "include/common.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"
`include "src/pipeline_com.sv"

module pc (
    input logic clk_i,
    input logic rst_i,
    bi_com.req branch_pred_o,
    pipeline_com.src pc_o
);

  common::addr_t pc_d, pc_q;
  core_common_pkg::br_packet_t ctrl_packet;
  core_frontend_pkg::br_pred_req_t branch_pred_req;
  core_frontend_pkg::br_pred_resp_t branch_pred_resp;
  logic flush;

  assign ctrl_packet = core_common_pkg::br_packet_t'(pc_o.ctrl_data);
  assign flush = pc_o.ctrl && !ctrl_packet.pred_correct;
  assign branch_pred_resp = core_frontend_pkg::br_pred_resp_t'(branch_pred_o.resp_data);
  assign branch_pred_req = '{
      pc: pc_q,
      ctrl: pc_o.ctrl,
      ctrl_data: ctrl_packet
  };
  assign branch_pred_o.valid = 1'b1;
  assign branch_pred_o.req_data = branch_pred_req;
  assign pc_o.valid = 1'b1;
  assign pc_o.data = branch_pred_resp.pc_packet;

  always_ff @(posedge clk_i) begin : pc_reg_driver
    pc_q <= pc_d;
  end : pc_reg_driver

  always_comb begin : next_pc
    if (rst_i) pc_d = common::PCINIT;
    else if (flush) pc_d = branch_pred_resp.next_pc;
    else if (!pc_o.consume) pc_d = pc_q;  // hold pc
    else pc_d = branch_pred_resp.next_pc;
  end : next_pc

  // Log
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log(
        "pc", $sformatf(
        "rst_i=%0b ack=%0b curr_pc=%016h pred_pc=%016h pred_target=%016h next_pc=%016h ctrl=%0b flush=%0b\n",
        rst_i,
        pc_o.consume,
        pc_q,
        branch_pred_resp.pc_packet.pc,
        branch_pred_resp.pc_packet.pred_info.target,
        pc_d,
        pc_o.ctrl,
        flush));
  end

endmodule

`endif
