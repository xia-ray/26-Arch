`ifndef FRONTEND_SV
`define FRONTEND_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/interface.sv"
`include "src/frontend/interface.sv"
`include "src/frontend/branch_pred.sv"
`include "src/frontend/pc.sv"
`include "src/frontend/instr_fetch.sv"
`include "src/frontend/instr_decode.sv"
`include "src/frontend/fusion_queue.sv"
`include "src/frontend/icache.sv"
`endif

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

`ifndef SYNTHESIS
  longint unsigned perf_pc_lane_cycles;
  longint unsigned perf_if_lane_cycles;
  longint unsigned perf_id_lane_cycles;
  longint unsigned perf_fb_lane_cycles;
  longint unsigned perf_fb_consume_cycles;
`endif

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

`ifndef SYNTHESIS
  always_ff @(posedge clk_i) begin
    if (rst_i) begin
      perf_pc_lane_cycles <= '0;
      perf_if_lane_cycles <= '0;
      perf_id_lane_cycles <= '0;
      perf_fb_lane_cycles <= '0;
      perf_fb_consume_cycles <= '0;
    end else begin
      perf_pc_lane_cycles <= perf_pc_lane_cycles +
          longint'(pc_if_reg_io.valid ? $countones(pc_if_reg_io.mask) : 0);
      perf_if_lane_cycles <= perf_if_lane_cycles + longint'($countones(if_id_reg_io.valid));
      perf_id_lane_cycles <= perf_id_lane_cycles + longint'(id_fusion_reg_io.valid_cnt);
      perf_fb_lane_cycles <= perf_fb_lane_cycles + longint'(frontend_backend_reg_src_o.valid_cnt);
      perf_fb_consume_cycles <= perf_fb_consume_cycles +
          longint'(frontend_backend_reg_src_o.consume_cnt);
    end
  end
`endif

  always_ff @(posedge clk_i) begin
    if (!rst_i) begin
      core_log_pkg::file_log(
        "frontend",
        $sformatf(
          "pc_valid=%0b pc_base=%016h if_valid=%b id_valid_cnt=%0d fb_valid_cnt=%0d fb_consume=%0d\n",
          pc_if_reg_io.valid,
          pc_if_reg_io.pc_base,
          if_id_reg_io.valid,
          id_fusion_reg_io.valid_cnt,
          frontend_backend_reg_src_o.valid_cnt,
          frontend_backend_reg_src_o.consume_cnt
        )
      );
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "pc_cnt=%0d if_cnt=%0d id_cnt=%0d fb_cnt=%0d fb_consume=%0d curr_pc_cnt=%0d curr_if_cnt=%0d curr_id_cnt=%0d curr_fb_cnt=%0d curr_fb_consume=%0d icache_req=%0b bus_req=%0b\n",
`ifndef SYNTHESIS
          perf_pc_lane_cycles,
          perf_if_lane_cycles,
          perf_id_lane_cycles,
          perf_fb_lane_cycles,
          perf_fb_consume_cycles,
`else
          0, 0, 0, 0, 0,
`endif
          pc_if_reg_io.valid ? $countones(pc_if_reg_io.mask) : 0,
          $countones(if_id_reg_io.valid),
          id_fusion_reg_io.valid_cnt,
          frontend_backend_reg_src_o.valid_cnt,
          frontend_backend_reg_src_o.consume_cnt,
          icache_bus_io.valid,
          bus_req_io.valid
        )
      );
    end
  end

endmodule

`endif
