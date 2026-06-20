`ifndef FRONTEND_SV
`define FRONTEND_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"

`include "src/interface.sv"
`include "src/frontend/interface.sv"
`include "src/frontend/branch_pred.sv"
`include "src/frontend/pc.sv"
`include "src/frontend/instr_fetch.sv"
`include "src/frontend/instr_decode.sv"
`include "src/frontend/fusion_queue.sv"
`include "src/frontend/icache.sv"

module frontend (
    input logic clk_i,
    input logic rst_i,
    // backend io
    frontend_backend_reg.src frontend_backend_reg_src_o,
    br_pred_update.receive br_pred_update_receive_i,
    // instruction memory bus
    ibus.req bus_req_io
);

  br_pred br_pred_io();
  pc_if_reg pc_if_reg_io();
  icache_bus icache_bus_io();
  if_id_reg if_id_reg_io();
  id_fusion_reg id_fusion_reg_io();

  branch_pred branch_pred_i (
    .clk(clk_i),
    .rst(rst_i),
    .resp_io(br_pred_io),
    .update_i(br_pred_update_receive_i)
  );

  pc pc_i (
    .clk(clk_i),
    .rst(rst_i),
    .br_pred_req_io(br_pred_io),
    .pc_if_reg_src_o(pc_if_reg_io)
  );

  instr_fetch instr_fetch_i (
    .clk(clk_i),
    .rst(rst_i),
    .pc_if_reg_dst_i(pc_if_reg_io),
    .if_id_reg_src_o(if_id_reg_io),
    .icache_req_io(icache_bus_io)
  );

  icache icache_i (
    .clk(clk_i),
    .rst(rst_i),
    .resp_io(icache_bus_io),
    .bus_req_io(bus_req_io)
  );

  instr_decode instr_decode_i (
    .clk(clk_i),
    .rst(rst_i),
    .if_id_reg_dst_i(if_id_reg_io),
    .id_fusion_reg_src_o(id_fusion_reg_io)
  );

  fusion_queue fusion_queue_i (
    .clk(clk_i),
    .rst(rst_i),
    .id_fusion_reg_dst_i(id_fusion_reg_io),
    .frontend_backend_reg_src(frontend_backend_reg_src_o)
  );

endmodule

`endif
