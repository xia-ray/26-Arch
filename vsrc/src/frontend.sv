`ifndef FRONTEND_SV
`define FRONTEND_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "src/pipeline_com.sv"
`include "src/bi_com.sv"

`include "src/frontend/branch_pred.sv"
`include "src/frontend/pc.sv"
`include "src/frontend/instr_fetch.sv"
`include "src/frontend/instr_decode.sv"
`include "src/frontend/fusion_queue.sv"

module frontend (
    input logic clk_i,
    input logic rst_i,
    // ibus
    output common::ibus_req_t ibus_req_o,
    input common::ibus_resp_t ibus_resp_i,
    // to backend
    pipeline_com.src instr_packet_o
);

  pipeline_com #(
      .DataT (core_frontend_pkg::pc_packet_t),
      .CtrlT(core_common_pkg::br_packet_t)
  ) pc_com ();
  bi_com #(
      .ReqT (core_frontend_pkg::br_pred_req_t),
      .RespT(core_frontend_pkg::br_pred_resp_t)
  ) branch_pred_com ();
  pipeline_com #(
      .DataT (core_frontend_pkg::fetch_packet_t),
      .CtrlT(core_common_pkg::br_packet_t)
  ) fetch_packet_com ();
  pipeline_com #(
      .DataT (core_frontend_pkg::decode_packet_t),
      .CtrlT(core_common_pkg::br_packet_t)
  ) decode_packet_com ();
  bi_com #(
      .ReqT (common::ibus_req_t),
      .RespT(common::u32)
  ) ibus_com ();

  common::ibus_req_t ibus_req;
  common::u32 ibus_resp_data;

  assign ibus_req = common::ibus_req_t'(ibus_com.req_data);
  assign ibus_req_o = ibus_req;
  assign ibus_com.accept = ibus_resp_i.addr_ok;
  assign ibus_com.done = ibus_resp_i.data_ok;
  assign ibus_resp_data = common::u32'(ibus_resp_i.data);
  assign ibus_com.resp_data = ibus_resp_data;

  branch_pred branch_pred_i (
      .clk_i (clk_i),
      .rst_i (rst_i),
      .pred_i(branch_pred_com)
  );

  pc pc_i (
      .clk_i        (clk_i),
      .rst_i        (rst_i),
      .branch_pred_o(branch_pred_com),
      .pc_o         (pc_com)
  );

  instr_fetch instr_fetch_i (
      .clk_i         (clk_i),
      .rst_i         (rst_i),
      .pc_i          (pc_com),
      .ibus          (ibus_com),
      .fetch_packet_o(fetch_packet_com)
  );

  instr_decode instr_decode_i (
      .clk_i          (clk_i),
      .rst_i          (rst_i),
      .fetch_packet_i (fetch_packet_com),
      .decode_packet_o(decode_packet_com)
  );

  fusion_queue fusion_queue_i (
      .clk_i          (clk_i),
      .rst_i          (rst_i),
      .decode_packet_i(decode_packet_com),
      .instr_packet_o (instr_packet_o)
  );

endmodule

`endif
