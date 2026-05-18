`ifndef __CORE_SV
`define __CORE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

module core
  import common::*;
  import core_pkg::*;
(
    /* Clock & Rest Pin */
    input logic clk, reset,
    /* IBus */
    output ibus_req_t ireq,
    input ibus_resp_t iresp,
    /* DBus */
    output dbus_req_t dreq,
    input dbus_resp_t dresp,
    input logic trint,
    swint,
    exint
);

/********************************************** CPU Core Implementation Begin */
logic ex_stall, ls_stall;
logic suppress_til_exu, suppress_til_lsu, suppress_til_wbu;
logic hdu_stall_til_exu, hdu_stall_til_lsu, hdu_stall_til_wbu;

/* Register Modules */
/* PC */
addr_t curr_pc, next_pc;
pc pc_inst (
    .clk    (clk),
    .rst    (reset),
    .curr_pc(curr_pc),
    .next_pc(next_pc),
    .stall  (ex_stall
        | ls_stall
        | hdu_stall_til_exu
        | hdu_stall_til_lsu
        | hdu_stall_til_wbu)
);
/* Register File */
rrbus_req_t  rf_rbus_req;
rrbus_resp_t rf_rbus_resp;
rwbus_req_t  rf_wbus_req;
reg_file rf_inst (
  .clk     (clk),
  .rst     (reset),
  .rbus_req(rf_rbus_req),
  .rbus_resp(rf_rbus_resp),
  .wbus_req(rf_wbus_req)
);
/* CSR File */
priv_t priv;
csr_rbus_req_t csr_rbus_req;
csr_rbus_resp_t csr_rbus_resp;
csr_wbus_req_t csr_wbus_req;
csr_trap_rbus_t csr_trap_rbus;
csr_trap_wbus_t csr_trap_wbus;
csr_mmu_rbus_t csr_mmu_rbus;
exc_op_t csr_exc_op;
csr_file csr_inst (
  .clk      (clk),
  .rst      (reset),
  .priv     (priv),
  // Lab5 does not use interrupts; tie them off to avoid floating board inputs.
  .csr_in   ('{trint: 1'b0, swint: 1'b0, exint: 1'b0}),
  .rbus_req (csr_rbus_req),
  .rbus_resp(csr_rbus_resp),
  .trap_rbus(csr_trap_rbus),
  .trap_wbus(csr_trap_wbus),
  .mmu_rbus (csr_mmu_rbus),
  .exc_op   (csr_exc_op),
  .wbus_req (csr_wbus_req)
);
/* MMU */
logic mmu_busy;
mmu_ireq_t mmu_ireq;
mmu_iresp_t mmu_iresp;
mmu_dreq_t mmu_dreq;
mmu_dresp_t mmu_dresp;
mmu mmu_inst(
  .clk(clk),
  .rst(reset),
  .busy(mmu_busy),
  .ireq(mmu_ireq),
  .iresp(mmu_iresp),
  .dreq(mmu_dreq),
  .dresp(mmu_dresp),
  .csr_bus(csr_mmu_rbus),
  .preq(dreq),
  .presp(dresp)
);

/* IFU Stage */
if_out_t if_out;
instr_state_t ifu_state;
logic rd_signal;
addr_t rd_dst_signal;
logic ack_rd_signal;
if_stage if_stage_inst (
    .curr_pc      (curr_pc),
    .next_pc      (next_pc),
    .state_out    (ifu_state),
    .ireq         (mmu_ireq),
    .iresp        (mmu_iresp),
    .rd_signal    (rd_signal),
    .rd_dst_signal(rd_dst_signal),
    .ack_rd_signal(ack_rd_signal),
    .out          (if_out)
);
/* IF-ID Register */
if_id_t if_id_in, if_id_out;
instr_state_t if_id_state_in, if_id_state_out;
assign if_id_in = '{
    pc:     if_out.pc,
    instr:  if_out.instr,
    exc:    if_out.exc
};
assign if_id_state_in = ifu_state;
logic br;
pipeline_register #(if_id_t, IFDEFAULT) if_id_reg (
    .clk      (clk),
    .rst      (reset),
    .flush    (br),
    .suppress (suppress_til_exu | suppress_til_lsu | suppress_til_wbu),
    .stall    (ex_stall
              | ls_stall
              | hdu_stall_til_exu
              | hdu_stall_til_lsu
              | hdu_stall_til_wbu),
    .state_in (if_id_state_in),
    .state_out(if_id_state_out),
    .din      (if_id_in),
    .dout     (if_id_out)
);
/* IDU Stage */
id_ex_t id_ex_in;
instr_state_t id_ex_state_in;
id_stage id_stage_inst (
    .in(if_id_out),
    .out(id_ex_in),
    .state_in(if_id_state_out),
    .state_out(id_ex_state_in),
    .priv(priv)
);
/* ID-EX Register */
id_ex_t id_ex_out;
instr_state_t id_ex_state_out;
pipeline_register #(id_ex_t, IDDEFAULT) id_ex_reg (
    .clk      (clk),
    .rst      (reset),
    .flush    (br),
    .suppress (suppress_til_exu | suppress_til_lsu | suppress_til_wbu),
    .stall    (ex_stall
              | ls_stall
              | hdu_stall_til_exu
              | hdu_stall_til_lsu
              | hdu_stall_til_wbu),
    .state_in (id_ex_state_in),
    .state_out(id_ex_state_out),
    .din      (id_ex_in),
    .dout     (id_ex_out)
);
/* EXU Stage */
ex_ls_t ex_ls_in;
instr_state_t ex_ls_state_in;
fwd_t fwd1, fwd2;
br_req_t br_req;
ex_stage ex_stage_inst (
    .in(id_ex_out),
    .out(ex_ls_in),
    .state_in(id_ex_state_out),
    .state_out(ex_ls_state_in),
    .clk(clk),
    .reset(reset),
    .rbus_req(rf_rbus_req),
    .rbus_resp(rf_rbus_resp),
    .csrbus_req(csr_rbus_req),
    .csrbus_resp(csr_rbus_resp),
    .fwd1(fwd1),
    .fwd2(fwd2),
    .stall(ex_stall),
    .br_req(br_req)
);
/* EX-LS Register */
ex_ls_t ex_ls_out;
instr_state_t ex_ls_state_out;
pipeline_register #(ex_ls_t, EXDEFAULT) ex_ls_reg (
    .clk      (clk),
    .rst      (reset),
    .flush    (ex_stall),
    .suppress (suppress_til_lsu | suppress_til_wbu),
    .stall    (ls_stall | hdu_stall_til_lsu | hdu_stall_til_wbu),
    .state_in (ex_ls_state_in),
    .state_out(ex_ls_state_out),
    .din      (ex_ls_in),
    .dout     (ex_ls_out)
);
/* LSU Stage */
ls_wb_t ls_wb_in;
instr_state_t ls_wb_state_in;
ls_stage ls_stage_inst (
    .in(ex_ls_out),
    .out(ls_wb_in),
    .state_in(ex_ls_state_out),
    .state_out(ls_wb_state_in),
    .dreq(mmu_dreq),
    .dresp(mmu_dresp),
    .stall(ls_stall)
);
/* LS-WB Register */
ls_wb_t ls_wb_out;
instr_state_t ls_wb_state_out;
pipeline_register #(ls_wb_t, LSDEFAULT) ls_wb_reg (
    .clk      (clk),
    .rst      (reset),
    .flush    (ls_stall),
    .suppress (suppress_til_wbu),
    .stall    (hdu_stall_til_wbu),
    .state_in (ls_wb_state_in),
    .state_out(ls_wb_state_out),
    .din      (ls_wb_in),
    .dout     (ls_wb_out)
);
/* WBU Stage */
wb_cmt_t wb_cmt_in;
instr_state_t wb_cmt_state_in;
wb_stage wb_stage_inst (
    .in(ls_wb_out),
    .out(wb_cmt_in),
    .state_in(ls_wb_state_out),
    .state_out(wb_cmt_state_in),
    .rwbus_req(rf_wbus_req),
    .csrwbus_req(csr_wbus_req)
);
/* WB-CMT Register */
wb_cmt_t wb_cmt_out;
instr_state_t wb_cmt_state_out;
pipeline_register #(wb_cmt_t, WBDEFAULT) wb_cmt_reg (
    .clk      (clk),
    .rst      (reset),
    .flush    (1'b0),
    .suppress ('0),
    .stall    (1'b0),
    .state_in (wb_cmt_state_in),
    .state_out(wb_cmt_state_out),
    .din      (wb_cmt_in),
    .dout     (wb_cmt_out)
);

/* FU */
forward_unit fu_inst (
  .id_ex(id_ex_out),
  .ex_ls(ex_ls_out),
  .ls_wb(ls_wb_out),
  .fwd1(fwd1),
  .fwd2(fwd2)
);

/* HDU */
hazard_detection_unit hdu_inst (
  .id_ex(id_ex_out),
  .ex_ls(ex_ls_out),
  .ls_wb(ls_wb_out),
  .stall_til_exu(hdu_stall_til_exu),
  .stall_til_lsu(hdu_stall_til_lsu),
  .stall_til_wbu(hdu_stall_til_wbu)
);

/* BU */
addr_t br_dst;
branch_unit bu_inst (
  .req(br_req),
  .br(br),
  .br_dst(br_dst)
);

/* Redirection Signal */
addr_t trap_dst;
logic take_trap;
redirection_signal rd_signal_inst (
  .clk        (clk),
  .rst        (reset),
  .br_dst     (br_dst),
  .trap_dst   (trap_dst),
  .dst        (rd_dst_signal),
  .take_br    (br),
  .take_trap  (take_trap),
  .has_signal (rd_signal),
  .ack        (ack_rd_signal)
);

/* Interrupt Signal */
interrupt_sig_t interrupt_info;
logic has_interrupt;
logic ack_interrupt;
interrupt_signal interrupt_signal_inst (
  .clk       (clk),
  .rst       (reset),
  .priv      (priv),
  .csr_trap_rbus(csr_trap_rbus),
  .dout      (interrupt_info),
  .has_signal(has_interrupt),
  .ack       (ack_interrupt)
);

/* Exception Unit */
assign csr_exc_op = (ls_wb_state_out.valid & !ls_wb_state_out.suppress) ?
                    ls_wb_out.exc_op : '0;

exception_unit exc_inst (
  .exc_op       ((wb_cmt_state_in.valid & !wb_cmt_state_in.suppress) ?
                  wb_cmt_in.exc_op : '0),
  .ex_eout      ((ex_ls_state_in.valid & !ex_ls_state_in.suppress) ?
                  ex_ls_in.exc : '0),
  .ls_eout      ((ls_wb_state_in.valid & !ls_wb_state_in.suppress) ?
                  ls_wb_in.exc : '0),
  .wb_eout      ((wb_cmt_state_in.valid & !wb_cmt_state_in.suppress) ?
                  wb_cmt_in.exc : '0),
  .interrupt_in (interrupt_info),
  .has_interrupt(has_interrupt),
  .ack_interrupt(ack_interrupt),
  .wb_state     (wb_cmt_state_in),
  .wb_pc_out    (wb_cmt_in.pc),
  .priv         (priv),
  .csr_trap_rbus(csr_trap_rbus),
  .csr_trap_wbus(csr_trap_wbus),
  .suppress_til_exu(suppress_til_exu),
  .suppress_til_lsu(suppress_til_lsu),
  .suppress_til_wbu(suppress_til_wbu),
  .nxt_pc       (trap_dst),
  .rd_pc        (take_trap)
);

/************************************************ CPU Core Implementation End */

`ifdef VERILATOR

int log_fd;
string log_queue[$];
string current_cycle_log;
logic [31:0] difftest_intr_no;
logic [31:0] difftest_exception_cause;
addr_t difftest_exception_pc;
logic difftest_has_exception;
logic difftest_commit_valid;

/*
 * wb_cmt_out is the registered commit boundary. By this point the CSR trap
 * write caused by wb_cmt_in has already landed, so DifftestArchEvent can be
 * driven directly from the committed exception.
 */
assign difftest_has_exception = wb_cmt_state_out.valid &&
                                !wb_cmt_state_out.suppress &&
                                wb_cmt_out.exc.present;
assign difftest_commit_valid = wb_cmt_state_out.valid &&
                               !wb_cmt_state_out.suppress &&
                               !wb_cmt_out.exc.present;
assign difftest_intr_no = '0;
assign difftest_exception_cause = difftest_has_exception ?
                                  wb_cmt_out.exc.cause[31:0] : '0;
assign difftest_exception_pc = difftest_has_exception ? wb_cmt_out.pc : '0;

initial begin
  if (`LOG_ENABLED) begin
    log_fd = $fopen("./log/cpu_state.log", "w");
  end else begin
    log_fd = 0;
  end
end
final begin
  if (log_fd != 0) begin
    $fclose(log_fd);
  end
end

u64 cycleCnt = 0;
u64 instrCnt = 0;
always_ff @(posedge clk) begin
  cycleCnt <= cycleCnt + 1;
  if (wb_cmt_state_out.valid && !wb_cmt_state_out.suppress) begin
    instrCnt <= instrCnt + 1;
  end

  if (`LOG_ENABLED && log_fd != 0) begin
    current_cycle_log = "";
    `CPU_LOG(
log_fd,
cycleCnt,
"---------------------------------------------------- Snapshot ---\n"
)
    `CPU_LOG(log_fd, cycleCnt, $sformatf("PC:\tcurr=%x\tnext=%x\n", curr_pc, next_pc))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("IF-ID:\t[%b, %b]\tpc=%x\tinstr=%x\n", if_id_state_out.valid, if_id_state_out.suppress, if_id_out.pc, if_id_out.instr))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("ID-EX:\t[%b, %b]\tpc=%x\tinstr=%x\trs1=%x\trs2=%x\n", id_ex_state_out.valid, id_ex_state_out.suppress, id_ex_out.pc, id_ex_out.instr, id_ex_out.rs1, id_ex_out.rs2))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("EX-LS:\t[%b, %b]\tpc=%x\tinstr=%x\tls_addr=%x\n", ex_ls_state_out.valid, ex_ls_state_out.suppress, ex_ls_out.pc, ex_ls_out.instr, ex_ls_out.ls_addr))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("LS-WB:\t[%b, %b]\tpc=%x\tinstr=%x\tskip=%b\n", ls_wb_state_out.valid, ls_wb_state_out.suppress, ls_wb_out.pc, ls_wb_out.instr, ls_wb_out.skip))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("WB-CMT:\t[%b, %b]\tpc=%x\tinstr=%x\twen=%b\twdest=%x\n", wb_cmt_state_out.valid, wb_cmt_state_out.suppress, wb_cmt_out.pc, wb_cmt_out.instr, wb_cmt_out.wen, wb_cmt_out.wdest))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("FU:\tfwd1={%b, %x}\tfwd2={%b, %x}\n", fwd1.overwrite, fwd1.data, fwd2.overwrite, fwd2.data))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("HDU:\tstall_til_exu=%b;\tstall_til_lsu=%b;\tstall_til_wbu=%b;\n", hdu_stall_til_exu, hdu_stall_til_lsu, hdu_stall_til_wbu))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("BU:\tbr=%b\tdst=%x\n", br, br_dst))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("RSU:\trd_sig=%b\trd_dst=%x\n", rd_signal, rd_dst_signal))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("EXC:\tsuppress={%b, %b, %b}\ttrap_dst=%x\ttake_trap=%b\n", suppress_til_exu, suppress_til_lsu, suppress_til_wbu, trap_dst, take_trap))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("Stalls:\tex=%b\tls=%b\thdu=%b\n", ex_stall, ls_stall, hdu_stall_til_exu | hdu_stall_til_lsu | hdu_stall_til_wbu))
    `CPU_LOG(log_fd, cycleCnt, $sformatf("Flush:\tbr=%b\ttrap=%b\n", br, take_trap))
    
    log_queue.push_back(current_cycle_log);
    if (log_queue.size() > 20) void'(log_queue.pop_front());

    if (cycleCnt < 100) begin
      $fwrite(log_fd, "%s", current_cycle_log);
    end else begin
      $fclose(log_fd);
      log_fd = $fopen("cpu_state.log", "w");
      foreach (log_queue[i]) begin
        $fwrite(log_fd, "%s", log_queue[i]);
      end
    end
    $fflush(log_fd);
  end
end


DifftestArchEvent DifftestArchEvent (
    .clock      (clk),
    .coreid     (0),
    .intrNO     (difftest_intr_no),
    .cause      (difftest_exception_cause),
    .exceptionPC(difftest_exception_pc)
);

DifftestInstrCommit DifftestInstrCommit (
    .clock   (clk),
    .coreid  (0),
    .index   (0),
    .valid   (difftest_commit_valid),
    .pc      (wb_cmt_out.pc),
    .instr   (wb_cmt_out.instr),
    .skip    (wb_cmt_out.skip),
    .isRVC   (0),
    .scFailed(0),
    .wen     (wb_cmt_out.wen),
    .wdest   (wb_cmt_out.wdest),
    .wdata   (wb_cmt_out.wdata)
);

DifftestArchIntRegState DifftestArchIntRegState (
    .clock (clk),
    .coreid(0),
    .gpr_0 (0),
    .gpr_1 (rf_inst.reg_data[1]),
    .gpr_2 (rf_inst.reg_data[2]),
    .gpr_3 (rf_inst.reg_data[3]),
    .gpr_4 (rf_inst.reg_data[4]),
    .gpr_5 (rf_inst.reg_data[5]),
    .gpr_6 (rf_inst.reg_data[6]),
    .gpr_7 (rf_inst.reg_data[7]),
    .gpr_8 (rf_inst.reg_data[8]),
    .gpr_9 (rf_inst.reg_data[9]),
    .gpr_10(rf_inst.reg_data[10]),
    .gpr_11(rf_inst.reg_data[11]),
    .gpr_12(rf_inst.reg_data[12]),
    .gpr_13(rf_inst.reg_data[13]),
    .gpr_14(rf_inst.reg_data[14]),
    .gpr_15(rf_inst.reg_data[15]),
    .gpr_16(rf_inst.reg_data[16]),
    .gpr_17(rf_inst.reg_data[17]),
    .gpr_18(rf_inst.reg_data[18]),
    .gpr_19(rf_inst.reg_data[19]),
    .gpr_20(rf_inst.reg_data[20]),
    .gpr_21(rf_inst.reg_data[21]),
    .gpr_22(rf_inst.reg_data[22]),
    .gpr_23(rf_inst.reg_data[23]),
    .gpr_24(rf_inst.reg_data[24]),
    .gpr_25(rf_inst.reg_data[25]),
    .gpr_26(rf_inst.reg_data[26]),
    .gpr_27(rf_inst.reg_data[27]),
    .gpr_28(rf_inst.reg_data[28]),
    .gpr_29(rf_inst.reg_data[29]),
    .gpr_30(rf_inst.reg_data[30]),
    .gpr_31(rf_inst.reg_data[31])
);

DifftestTrapEvent DifftestTrapEvent (
    .clock   (clk),
    .coreid  (0),
    .valid   (wb_cmt_out.trap),
    .code    (rf_inst.reg_data[10][2:0]),
    .pc      (wb_cmt_out.pc),
    .cycleCnt(cycleCnt),
    .instrCnt(instrCnt)
);

DifftestCSRState DifftestCSRState (
    .clock         (clk),
    .coreid        (0),
    .priviledgeMode(csr_inst.priv), 
    .mstatus       (csr_inst.mstatus),
    .sstatus       (csr_inst.sstatus),
    .mepc          (csr_inst.mepc),
    .sepc          (csr_inst.sepc),
    .mtval         (csr_inst.mtval),
    .stval         (csr_inst.stval),
    .mtvec         (csr_inst.mtvec),
    .stvec         (csr_inst.stvec),
    .mcause        (csr_inst.mcause), 
    .scause        (csr_inst.scause),
    .satp          (csr_inst.satp),
    .mip           (csr_inst.mip),
    .mie           (csr_inst.mie),
    .mscratch      (csr_inst.mscratch),
    .sscratch      (csr_inst.sscratch),
    .mideleg       (csr_inst.mideleg),
    .medeleg       (csr_inst.medeleg)
);
`endif
endmodule
`endif
