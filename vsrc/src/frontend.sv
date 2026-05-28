`ifndef __FRONTEND_SV
`define __FRONTEND_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"

`include "src/frontend/pc.sv"
`include "src/frontend/instr_fetch.sv"
`include "src/frontend/instr_decode.sv"

module frontend (
  input clk, rst,
  // ibus
  output common::ibus_req_t ibus_req,
  input common::ibus_resp_t ibus_resp,
  // to dispatch
  output core_common_pkg::decode_packet_t decode_packet,
  output logic ready,
  input logic ack
);

common::addr_t curr_pc;
logic pc_ack;
logic fetch_ack;
pc pc_inst(
  .clk(clk),
  .rst(rst),
  .ack(pc_ack),
  .curr_pc(curr_pc)
);

core_frontend_pkg::fetch_packet_t fetch_packet;
logic fetch_packet_valid;

instr_fetch instr_fetch_inst(
  .clk(clk),
  .rst(rst),
  .ack(fetch_ack),
  .curr_pc(curr_pc),
  .pc_ack(pc_ack),
  .ibus_req(ibus_req),
  .ibus_resp(ibus_resp),
  .fetch_packet(fetch_packet),
  .ready(fetch_packet_valid)
);

instr_decode instr_decode_inst(
  .clk(clk),
  .rst(rst),
  .fetch_packet(fetch_packet),
  .fetch_packet_valid(fetch_packet_valid),
  .fetch_packet_ack(fetch_ack),
  .ack(ack),
  .decode_packet(decode_packet),
  .ready(ready)
);

endmodule

`endif
