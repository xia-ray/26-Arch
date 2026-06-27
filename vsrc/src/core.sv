`ifndef CORE_SV
`define CORE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/interface.sv"
`include "src/frontend.sv"
`include "src/backend.sv"
`include "src/mem_adapter.sv"
`endif

/*
 * core
 *
 * Top-level CPU wrapper that connects frontend, backend, and memory adapter to
 * the external memory bus.
 *
 * Timing contract:
 * - Frontend/backend and memory traffic use shared interfaces.
 * - External instruction requests are intentionally unused; instruction and data
 *   cache misses are arbitrated onto the external data bus by mem_adapter.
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

  frontend_backend_reg frontend_backend_io();
  br_pred_update br_pred_update_io();
  ibus ibus_io();
  dbus dbus_io();
`ifdef VERILATOR
  localparam int TRACE_COMMIT_WIDTH = core_conf_pkg::ISSUE_WIDTH * 2;

  logic trace_commit_valid[TRACE_COMMIT_WIDTH];
  logic trace_commit_skip[TRACE_COMMIT_WIDTH];
  common::addr_t trace_commit_pc[TRACE_COMMIT_WIDTH];
  core_common_pkg::instr_word_t trace_commit_instr_word[TRACE_COMMIT_WIDTH];
  logic trace_commit_wen[TRACE_COMMIT_WIDTH];
  common::creg_addr_t trace_commit_wdest[TRACE_COMMIT_WIDTH];
  common::word_t trace_commit_wdata[TRACE_COMMIT_WIDTH];
  common::word_t trace_gpr[32];
  logic [63 : 0] trace_cycle_cnt;
  logic [63 : 0] trace_instr_cnt;
  logic trace_trap_valid;
  common::addr_t trace_trap_pc;

  localparam core_common_pkg::instr_word_t TEST_END_INSTR = 32'h0005_006b;
`endif

`ifndef SYNTHESIS
  longint unsigned perf_cycle_cnt;
  longint unsigned perf_commit_instr_cnt;
  longint unsigned perf_commit_group_cnt;
  longint unsigned perf_commit_hist[core_conf_pkg::ISSUE_WIDTH + 1];
  longint unsigned perf_frontend_empty_cnt;
  longint unsigned perf_no_commit_cnt;
  longint unsigned perf_flush_cnt;
`endif

  assign ireq_o = '0;
`ifdef VERILATOR
  assign trace_gpr[0] = '0;
  for (genvar i = 1; i < 32; i++) begin : gen_trace_gpr
    assign trace_gpr[i] = backend_i.creg_file_i.regs_q[i - 1];
  end
`endif

  frontend frontend_i (
      .clk_i(clk_i),
      .rst_i(reset_i),
      .frontend_backend_reg_src_o(frontend_backend_io),
      .br_pred_update_receive_i(br_pred_update_io),
      .bus_req_io(ibus_io)
  );

  backend backend_i (
      .clk(clk_i),
      .rst(reset_i),
      .dbus_o(dbus_io),
      .instr_packet_i(frontend_backend_io),
      .br_pred_update_o(br_pred_update_io)
  );

  mem_adapter mem_adapter_i (
      .clk(clk_i),
      .rst(reset_i),
      .ibus_resp_io(ibus_io),
      .dbus_resp_io(dbus_io),
      .mem_req_o(dreq_o),
      .mem_resp_o(dresp_i)
  );

`ifdef VERILATOR
  always_ff @(posedge clk_i) begin : difftest_trace_driver
    if (reset_i) begin
      trace_commit_valid <= '{default: 1'b0};
      trace_commit_skip <= '{default: 1'b0};
      trace_commit_pc <= '{default: '0};
      trace_commit_instr_word <= '{default: '0};
      trace_commit_wen <= '{default: 1'b0};
      trace_commit_wdest <= '{default: '0};
      trace_commit_wdata <= '{default: '0};
      trace_cycle_cnt <= '0;
      trace_instr_cnt <= '0;
      trace_trap_valid <= 1'b0;
      trace_trap_pc <= '0;
    end else begin
      core_common_pkg::issue_size_t trace_lsq_idx;
      int trace_idx;
      int arch_commit_cnt;

      trace_cycle_cnt <= trace_cycle_cnt + 64'd1;
      trace_trap_valid <= 1'b0;
      trace_trap_pc <= '0;
      trace_lsq_idx = '0;
      trace_idx = 0;
      arch_commit_cnt = 0;

      for (int i = 0; i < TRACE_COMMIT_WIDTH; i++) begin
        trace_commit_valid[i] <= 1'b0;
        trace_commit_skip[i] <= 1'b0;
        trace_commit_pc[i] <= '0;
        trace_commit_instr_word[i] <= '0;
        trace_commit_wen[i] <= 1'b0;
        trace_commit_wdest[i] <= '0;
        trace_commit_wdata[i] <= '0;
      end

      for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
        if (core_common_pkg::issue_size_t'(i) < backend_i.rob_cmt_io.cmt_cnt) begin
          logic fused_entry;
          logic peripheral_skip;
          core_backend_pkg::rob_entry_t entry;

          entry = backend_i.rob_cmt_io.entries[i];
          fused_entry = entry.fuse_cnt != '0;
          peripheral_skip =
              entry.is_ls &&
              trace_lsq_idx < backend_i.lsq_cmt_io.cmt_cnt &&
              !backend_i.lsq_cmt_io.entries[int'(trace_lsq_idx)].addr[31];

          for (int fuse_idx = 0; fuse_idx < 2; fuse_idx++) begin
            if (fuse_idx <= int'(entry.fuse_cnt) && trace_idx < TRACE_COMMIT_WIDTH) begin
              int pc_back_cnt;
              logic final_fused_instr;

              pc_back_cnt = int'(entry.fuse_cnt) - fuse_idx;
              final_fused_instr = fuse_idx == int'(entry.fuse_cnt);

              trace_commit_valid[trace_idx] <= 1'b1;
              trace_commit_skip[trace_idx] <= fused_entry || peripheral_skip;
              trace_commit_pc[trace_idx] <= entry.pc - common::addr_t'(pc_back_cnt * 4);
              trace_commit_instr_word[trace_idx] <=
                  fused_entry && !final_fused_instr ? entry.fuse_head_instr_word :
                                                       entry.instr_word;
              trace_commit_wen[trace_idx] <=
                  final_fused_instr && entry.creg_dst.wen && entry.creg_dst.rd != '0;
              trace_commit_wdest[trace_idx] <= entry.creg_dst.rd;
              trace_commit_wdata[trace_idx] <= entry.dst_data;

              if (final_fused_instr && entry.instr_word == TEST_END_INSTR) begin
                trace_trap_valid <= 1'b1;
                trace_trap_pc <= entry.pc;
              end

              trace_idx++;
              arch_commit_cnt++;
            end
          end

          if (entry.is_ls) begin
            trace_lsq_idx++;
          end
        end
      end
      trace_instr_cnt <= trace_instr_cnt + 64'(arch_commit_cnt);
    end
  end

  for (genvar i = 0; i < TRACE_COMMIT_WIDTH; i++) begin : gen_difftest_instr_commit
    DifftestInstrCommit DifftestInstrCommit (
        .clock   (clk_i),
        .coreid  (0),
        .index   (i),
        .valid   (trace_commit_valid[i]),
        .pc      (trace_commit_pc[i]),
        .instr   (trace_commit_instr_word[i]),
        .skip    (trace_commit_skip[i]),
        .isRVC   (0),
        .scFailed(0),
        .wen     (trace_commit_wen[i]),
        .wdest   ({3'b0, trace_commit_wdest[i]}),
        .wdata   (trace_commit_wdata[i])
    );
  end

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
      .pc      (trace_trap_pc),
      .cycleCnt(trace_cycle_cnt),
      .instrCnt(trace_instr_cnt)
  );

  DifftestCSRState DifftestCSRState (
      .clock         (clk_i),
      .coreid        (0),
      .priviledgeMode(3),
      .mstatus       (0),
      .sstatus       (0),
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

`ifndef SYNTHESIS
  always_ff @(posedge clk_i) begin : perf_counter_driver
    if (reset_i) begin
      perf_cycle_cnt <= '0;
      perf_commit_instr_cnt <= '0;
      perf_commit_group_cnt <= '0;
      perf_commit_hist <= '{default: '0};
      perf_frontend_empty_cnt <= '0;
      perf_no_commit_cnt <= '0;
      perf_flush_cnt <= '0;
    end else begin
      perf_cycle_cnt <= perf_cycle_cnt + 1;
      perf_commit_instr_cnt <= perf_commit_instr_cnt + longint'(backend_i.rob_cmt_io.cmt_cnt);
      perf_commit_group_cnt <= perf_commit_group_cnt + longint'(backend_i.rob_cmt_io.cmt_cnt != '0);
      perf_commit_hist[int'(backend_i.rob_cmt_io.cmt_cnt)] <=
          perf_commit_hist[int'(backend_i.rob_cmt_io.cmt_cnt)] + 1;
      perf_frontend_empty_cnt <= perf_frontend_empty_cnt +
          longint'(frontend_backend_io.valid_cnt == '0);
      perf_no_commit_cnt <= perf_no_commit_cnt + longint'(backend_i.rob_cmt_io.cmt_cnt == '0);
      perf_flush_cnt <= perf_flush_cnt + longint'(br_pred_update_io.valid &&
          !br_pred_update_io.br_packet.pred_correct);
    end
  end
`endif

  always_ff @(posedge clk_i) begin
    if (!reset_i) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "cycle=%0d commit_instr=%0d commit_group=%0d cmt0=%0d cmt1=%0d cmt2=%0d frontend_empty=%0d no_commit=%0d flush=%0d fb_cnt=%0d fb_consume=%0d ibus=%0b dbus=%0b mem=%0b mem_done=%0b\n",
`ifndef SYNTHESIS
          perf_cycle_cnt,
          perf_commit_instr_cnt,
          perf_commit_group_cnt,
          perf_commit_hist[0],
          perf_commit_hist[1],
          perf_commit_hist[2],
          perf_frontend_empty_cnt,
          perf_no_commit_cnt,
          perf_flush_cnt,
`else
          0, 0, 0, 0, 0, 0, 0, 0, 0,
`endif
          frontend_backend_io.valid_cnt,
          frontend_backend_io.consume_cnt,
          ibus_io.valid,
          dbus_io.valid,
          dreq_o.valid,
          dresp_i.data_ok
        )
      );
      core_log_pkg::file_log(
        "core",
        $sformatf(
          "fb_valid_cnt=%0d fb_consume=%0d ibus_valid=%0b dbus_valid=%0b mem_valid=%0b mem_addr=%016h\n",
          frontend_backend_io.valid_cnt,
          frontend_backend_io.consume_cnt,
          ibus_io.valid,
          dbus_io.valid,
          dreq_o.valid,
          dreq_o.addr
        )
      );
    end
  end

  /***************************************************** CPU Implementation End */

endmodule
`endif
