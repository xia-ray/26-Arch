`ifdef VERILATOR
/* verilator lint_off UNOPTFLAT */
`include "include/common.sv"
`include "src/core.sv"
`include "util/IBusToCBus.sv"
`include "util/DBusToCBus.sv"
`include "util/CBusArbiter.sv"

module SimTop
  import common::*;
(
    input         clock,
    input         reset,
    input  [63:0] io_logCtrl_log_begin,
    input  [63:0] io_logCtrl_log_end,
    input  [63:0] io_logCtrl_log_level,
    input         io_perfInfo_clean,
    input         io_perfInfo_dump,
    output        io_uart_out_valid,
    output [ 7:0] io_uart_out_ch,
    output        io_uart_in_valid,
    input  [ 7:0] io_uart_in_ch
);

  cbus_req_t  oreq;
  cbus_resp_t oresp;
  logic trint, swint, exint;

  ibus_req_t  ireq;
  ibus_resp_t iresp;
  dbus_req_t  dreq;
  dbus_resp_t dresp;
  cbus_req_t icreq, dcreq;
  cbus_resp_t icresp, dcresp;

  logic trace_commit_valid[core_conf_pkg::ISSUE_WIDTH];
  logic trace_commit_skip[core_conf_pkg::ISSUE_WIDTH];
  common::addr_t trace_commit_pc[core_conf_pkg::ISSUE_WIDTH];
  core_common_pkg::instr_word_t trace_commit_instr_word[core_conf_pkg::ISSUE_WIDTH];
  logic trace_commit_wen[core_conf_pkg::ISSUE_WIDTH];
  common::creg_addr_t trace_commit_wdest[core_conf_pkg::ISSUE_WIDTH];
  common::word_t trace_commit_wdata[core_conf_pkg::ISSUE_WIDTH];
  common::word_t trace_gpr[32];
  logic [63 : 0] trace_cycle_cnt;
  logic [63 : 0] trace_instr_cnt;
  logic trace_trap_valid;
  common::addr_t trace_trap_pc;

  localparam core_common_pkg::instr_word_t TEST_END_INSTR = 32'h0005_006b;

  core core_i (
      .clk_i  (clock),
      .reset_i(reset),
      .ireq_o (ireq),
      .iresp_i(iresp),
      .dreq_o (dreq),
      .dresp_i(dresp),
      .trint_i(trint),
      .swint_i(swint),
      .exint_i(exint)
  );

  assign trace_gpr[0] = '0;
  for (genvar i = 1; i < 32; i++) begin : gen_trace_gpr
    assign trace_gpr[i] = core_i.backend_i.creg_file_i.regs_q[i - 1];
  end

  always_ff @(posedge clock) begin : difftest_trace_driver
    if (reset) begin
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
      trace_cycle_cnt <= trace_cycle_cnt + 64'd1;
      trace_instr_cnt <= trace_instr_cnt + 64'(core_i.backend_i.rob_cmt_io.cmt_cnt);
      trace_trap_valid <= 1'b0;
      trace_trap_pc <= '0;

      for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
        trace_commit_valid[i] <=
            core_common_pkg::issue_size_t'(i) < core_i.backend_i.rob_cmt_io.cmt_cnt;
        trace_commit_skip[i] <= 1'b0;
        trace_commit_pc[i] <= core_i.backend_i.rob_cmt_io.entries[i].pc;
        trace_commit_instr_word[i] <= core_i.backend_i.rob_cmt_io.entries[i].instr_word;
        trace_commit_wen[i] <= core_i.backend_i.rob_cmt_io.entries[i].creg_dst.wen &&
            core_i.backend_i.rob_cmt_io.entries[i].creg_dst.rd != '0;
        trace_commit_wdest[i] <= core_i.backend_i.rob_cmt_io.entries[i].creg_dst.rd;
        trace_commit_wdata[i] <= core_i.backend_i.rob_cmt_io.entries[i].dst_data;

        if (core_common_pkg::issue_size_t'(i) < core_i.backend_i.rob_cmt_io.cmt_cnt &&
            core_i.backend_i.rob_cmt_io.entries[i].instr_word == TEST_END_INSTR) begin
          trace_trap_valid <= 1'b1;
          trace_trap_pc <= core_i.backend_i.rob_cmt_io.entries[i].pc;
        end
      end
    end
  end

  for (genvar i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin : gen_difftest_instr_commit
    DifftestInstrCommit DifftestInstrCommit (
        .clock   (clock),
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
      .clock (clock),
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
      .clock   (clock),
      .coreid  (0),
      .valid   (trace_trap_valid),
      .code    (0),
      .pc      (trace_trap_pc),
      .cycleCnt(trace_cycle_cnt),
      .instrCnt(trace_instr_cnt)
  );

  DifftestCSRState DifftestCSRState (
      .clock         (clock),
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

  IBusToCBus icvt (.*);
  DBusToCBus dcvt (.*);
  CBusArbiter mux (
      .clk(clock),
      .reset,
      .ireqs({icreq, dcreq}),
      .iresps({icresp, dcresp}),
      .*
  );

  RAMHelper2 ram (
      .clk(clock),
      .reset,
      .oreq,
      .oresp,
      .trint,
      .swint,
      .exint
  );

  assign {io_uart_out_valid, io_uart_out_ch, io_uart_in_valid} = '0;

endmodule
/* verilator lint_on UNOPTFLAT */
`endif
