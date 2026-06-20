`ifndef CORE_SV
`define CORE_SV

`ifdef VERILATOR
`include "include/common.sv"
`endif
`include "include/core/core_common_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/uni_com.sv"
`include "src/pipeline_com.sv"
`include "src/frontend.sv"
`include "src/backend.sv"
`include "src/mem_adapter.sv"

/*
 * core
 *
 * Top-level CPU wrapper that connects frontend, backend, and memory adapter to
 * the external memory bus and difftest trace signals.
 *
 * Timing contract:
 * - The frontend/backend instruction channel is a pipeline_com. Backend control
 *   may be visible to the frontend combinationally in the same cycle.
 * - External instruction requests are intentionally unused; all memory traffic
 *   is routed through the external data bus via mem_adapter.
 * - Trap reporting is derived from committed instructions only. Speculative or
 *   flushed instructions must never affect trace/trap outputs.
 * - The top level does not add storage between pipeline stages; ordering and
 *   recovery guarantees are provided by the submodules.
 */
module core
  import common::*;
(
    input  logic       clk_i,
    input  logic       reset_i,
    output ibus_req_t  ireq_o,
    input  ibus_resp_t iresp_i,
    output dbus_req_t  dreq_o,
    input  dbus_resp_t dresp_i,
    input  logic       trint_i,
    input  logic       swint_i,
    input  logic       exint_i
);

  /*************************************************** CPU Implementation Begin */

  pipeline_com #(
      .DataT (core_common_pkg::instr_packet_t),
      .CtrlT(core_common_pkg::br_packet_t)
  ) instr_packet_com ();
  logic backend_busy;
  bi_com #(
      .ReqT (common::ibus_req_t),
      .RespT(common::u32)
  ) frontend_ibus_com ();
  bi_com #(
      .ReqT (common::dbus_req_t),
      .RespT(common::word_t)
  ) dbus_com ();
  bi_com #(
      .ReqT (core_backend_pkg::mem_adapter_wreq_t),
      .RespT(core_backend_pkg::mem_adapter_wresp_t)
  ) mem_write_com ();
  bi_com #(
      .ReqT (core_backend_pkg::mem_adapter_rreq_t),
      .RespT(core_backend_pkg::mem_adapter_rresp_t)
  ) mem_read_com[core_conf_pkg::LSU_CNT] ();

  logic trace_commit_valid;
  logic trace_commit_skip;
  common::addr_t trace_commit_pc;
  core_common_pkg::instr_word_t trace_commit_instr_word;
  logic trace_commit_wen;
  common::creg_addr_t trace_commit_wdest;
  common::word_t trace_commit_wdata;
  common::word_t trace_gpr[31 : 0];
  logic [63 : 0] trace_cycle_cnt;
  logic [63 : 0] trace_instr_cnt;
  logic trace_trap_valid;

  localparam core_common_pkg::instr_word_t TEST_END_INSTR = 32'h0005_006b;

  assign trace_trap_valid = trace_commit_valid && trace_commit_instr_word == TEST_END_INSTR;
  assign ireq_o = '0;
  assign dreq_o = common::dbus_req_t'(dbus_com.req_data);
  assign dbus_com.accept = dresp_i.addr_ok;
  assign dbus_com.done = dresp_i.data_ok;
  assign dbus_com.resp_data = common::word_t'(dresp_i.data);

  frontend frontend_i (
      .clk_i(clk_i),
      .rst_i(reset_i),
      .ibus_o(frontend_ibus_com),
      .instr_packet_o(instr_packet_com)
  );

  backend backend_i (
      .clk_i(clk_i),
      .rst_i(reset_i),
      .mem_read_o(mem_read_com),
      .mem_write_o(mem_write_com),
      .instr_packet_i(instr_packet_com),
      .busy_o(backend_busy)
  );

  mem_adapter mem_adapter_i (
      .clk_i  (clk_i),
      .rst_i  (reset_i),
      .ibus_i (frontend_ibus_com),
      .dbus_o (dbus_com),
      .read_i (mem_read_com),
      .write_i(mem_write_com)
  );

  logic unused_core_inputs;
  assign unused_core_inputs = &{
      1'b0, iresp_i.addr_ok, iresp_i.data_ok, iresp_i.data, trint_i, swint_i, exint_i,
      backend_busy, 1'b0
  };

  always_ff @(posedge clk_i) begin : difftest_trace_driver
    if (reset_i) begin
      trace_commit_valid <= 1'b0;
      trace_commit_skip <= 1'b0;
      trace_commit_pc <= '0;
      trace_commit_instr_word <= '0;
      trace_commit_wen <= 1'b0;
      trace_commit_wdest <= '0;
      trace_commit_wdata <= '0;
      trace_cycle_cnt <= '0;
      trace_instr_cnt <= '0;
      for (int i = 0; i < 32; i++) trace_gpr[i] <= '0;
    end else begin
      trace_cycle_cnt <= trace_cycle_cnt + 64'd1;
      trace_instr_cnt <= trace_instr_cnt + (backend_i.rob_head_ack ? 64'd1 : 64'd0);
      trace_commit_valid <= backend_i.rob_head_ack;
      trace_commit_skip <= backend_i.rob_head_ack && backend_i.rob_head.is_ls &&
          backend_i.commit_i.lsq_head.ls_type == core_common_pkg::LS_LOAD &&
          backend_i.commit_i.lsq_head.addr == 64'h0000_0000_2000_3000;
      trace_commit_pc <= backend_i.rob_head.pc;
      trace_commit_instr_word <= backend_i.rob_head.instr_word;
      trace_commit_wen <= backend_i.rob_head_ack && backend_i.rob_head.creg_dst.wen;
      trace_commit_wdest <= backend_i.rob_head.creg_dst.rd;
      trace_commit_wdata <= backend_i.rob_head.dst_data;
      trace_gpr[0] <= '0;
      for (int i = 1; i < 32; i++) trace_gpr[i] <= backend_i.creg_file_i.regs[i-1];
      if (backend_i.creg_wreq.en && backend_i.creg_wreq.rd != '0)
        trace_gpr[backend_i.creg_wreq.rd] <= backend_i.creg_wreq.data;
      if (backend_i.rob_head_ack &&
		    backend_i.rob_head.creg_dst.wen &&
		    backend_i.rob_head.creg_dst.rd != '0)
        trace_gpr[backend_i.rob_head.creg_dst.rd] <= backend_i.rob_head.dst_data;
      trace_gpr[0] <= '0;
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("core", $sformatf(
                           "reset_i=%0b instr_valid=%0b instr_consume=%0b backend_busy=%0b trace_valid=%0b trace_skip=%0b trace_pc=%016h trace_instr=%08h trace_wen=%0b trace_wdest=%0d trace_wdata=%016h\n",
                           reset_i,
                           instr_packet_com.valid,
                           instr_packet_com.consume,
                           backend_busy,
                           trace_commit_valid,
                           trace_commit_skip,
                           trace_commit_pc,
                           trace_commit_instr_word,
                           trace_commit_wen,
                           trace_commit_wdest,
                           trace_commit_wdata
                           ));
    core_log_pkg::perf_log("core", $sformatf(
                           "cycle=%0d instr=%0d commit=%0b backend_busy=%0b frontend_valid=%0b frontend_consume=%0b ipc_milli=%0d\n",
                           trace_cycle_cnt,
                           trace_instr_cnt,
                           trace_commit_valid,
                           backend_busy,
                           instr_packet_com.valid,
                           instr_packet_com.consume,
                           trace_cycle_cnt == '0 ? 64'd0 :
                               (trace_instr_cnt * 64'd1000) / trace_cycle_cnt
                           ));
  end

  /***************************************************** CPU Implementation End */

`ifdef VERILATOR
  DifftestInstrCommit DifftestInstrCommit (
      .clock   (clk_i),
      .coreid  (0),
      .index   (0),
      .valid   (trace_commit_valid),
      .pc      (trace_commit_pc),
      .instr   (trace_commit_instr_word),
      .skip    (trace_commit_skip),
      .isRVC   (0),
      .scFailed(0),
      .wen     (trace_commit_wen),
      .wdest   ({3'b0, trace_commit_wdest}),
      .wdata   (trace_commit_wdata)
  );

  DifftestArchIntRegState DifftestArchIntRegState (
      .clock (clk_i),
      .coreid(0),
      .gpr_0 (trace_gpr[0]),
      .gpr_1 (trace_gpr[1]),
      .gpr_2 (trace_gpr[2]),
      .gpr_3 (trace_gpr[3]),
      .gpr_4 (trace_gpr[4]),
      .gpr_5 (trace_gpr[5]),
      .gpr_6 (trace_gpr[6]),
      .gpr_7 (trace_gpr[7]),
      .gpr_8 (trace_gpr[8]),
      .gpr_9 (trace_gpr[9]),
      .gpr_10(trace_gpr[10]),
      .gpr_11(trace_gpr[11]),
      .gpr_12(trace_gpr[12]),
      .gpr_13(trace_gpr[13]),
      .gpr_14(trace_gpr[14]),
      .gpr_15(trace_gpr[15]),
      .gpr_16(trace_gpr[16]),
      .gpr_17(trace_gpr[17]),
      .gpr_18(trace_gpr[18]),
      .gpr_19(trace_gpr[19]),
      .gpr_20(trace_gpr[20]),
      .gpr_21(trace_gpr[21]),
      .gpr_22(trace_gpr[22]),
      .gpr_23(trace_gpr[23]),
      .gpr_24(trace_gpr[24]),
      .gpr_25(trace_gpr[25]),
      .gpr_26(trace_gpr[26]),
      .gpr_27(trace_gpr[27]),
      .gpr_28(trace_gpr[28]),
      .gpr_29(trace_gpr[29]),
      .gpr_30(trace_gpr[30]),
      .gpr_31(trace_gpr[31])
  );

  DifftestTrapEvent DifftestTrapEvent (
      .clock   (clk_i),
      .coreid  (0),
      .valid   (trace_trap_valid),
      .code    (0),
      .pc      (trace_commit_pc),
      .cycleCnt(trace_cycle_cnt),
      .instrCnt(trace_instr_cnt)
  );

  DifftestCSRState DifftestCSRState (
      .clock         (clk_i),
      .coreid        (0),
      .priviledgeMode(3),
      .mstatus       (0),
      .sstatus       (0  /* mstatus & SSTATUS_MASK */),
      .mepc          (0),
      .sepc          (0),
      .mtval         (0),
      .stval         (0),
      .mtvec         (0),
      .stvec         (0),
      .mcause        (0),
      .scause        (0),
      .satp          (0),
      .mip           (0),
      .mie           (0),
      .mscratch      (0),
      .sscratch      (0),
      .mideleg       (0),
      .medeleg       (0)
  );
`endif
endmodule
`endif
