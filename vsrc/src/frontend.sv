`ifndef FRONTEND_SV
`define FRONTEND_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"

`include "src/frontend/pc.sv"
`include "src/frontend/instr_fetch.sv"
`include "src/frontend/instr_decode.sv"

module frontend (
    input logic clk_i,
    input logic rst_i,
    // ibus
    output common::ibus_req_t ibus_req_o,
    input common::ibus_resp_t ibus_resp_i,
    // to dispatch
    output core_common_pkg::decode_packet_t decode_packet_o,
    output logic ready_o,
    input logic ack_i
);

  common::addr_t curr_pc;
  logic pc_ack;
  logic fetch_ack;
  pc pc_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .ack_i(pc_ack),
      .curr_pc_o(curr_pc)
  );

  core_frontend_pkg::fetch_packet_t fetch_packet;
  logic fetch_packet_valid;

  instr_fetch instr_fetch_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .ack_i(fetch_ack),
      .curr_pc_i(curr_pc),
      .pc_ack_o(pc_ack),
      .ibus_req_o(ibus_req_o),
      .ibus_resp_i(ibus_resp_i),
      .fetch_packet_o(fetch_packet),
      .ready_o(fetch_packet_valid)
  );

  instr_decode instr_decode_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .fetch_packet_i(fetch_packet),
      .fetch_packet_valid_i(fetch_packet_valid),
      .fetch_packet_ack_o(fetch_ack),
      .ack_i(ack_i),
      .decode_packet_o(decode_packet_o),
      .ready_o(ready_o)
  );

endmodule

`endif
