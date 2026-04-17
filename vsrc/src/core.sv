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
logic ex_stall, ls_stall, fwd_stall;
logic flush_til_exu, flush_til_lsu, flush_til_wbu;

/* Register Modules */
/* PC */
addr_t curr_pc, next_pc;
pc pc_inst (
    .clk    (clk),
    .rst    (reset),
    .curr_pc(curr_pc),
    .next_pc(next_pc),
    .stall  (ex_stall | ls_stall | hdu_stall)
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
csr_file csr_inst (
  .clk      (clk),
  .rst      (reset),
  .priv     (priv),
  .rbus_req (csr_rbus_req),
  .rbus_resp(csr_rbus_resp),
  .trap_rbus(csr_trap_rbus),
  .trap_wbus(csr_trap_wbus),
  .exc_op   (ls_wb_out.exc_op),
  .wbus_req (csr_wbus_req)
);
/* IFU */
if_out_t if_out;
logic rd_signal;
addr_t rd_dst_signal;
logic ack_rd_signal;
instr_fetch_unit ifu_inst (
    /* PC */
    .curr_pc      (curr_pc),
    .next_pc      (next_pc),
    /* IBus */
    .ibus_req     (ireq),
    .ibus_resp    (iresp),
    /* Branch */
    .rd_signal    (rd_signal),
    .rd_dst_signal(rd_dst_signal),
    .ack_rd_signal(ack_rd_signal),
    /* Output */
    .out          (if_out)
);
/* IF-ID Register */
if_id_t if_id_in, if_id_out;
assign if_id_in = '{
    pc:     if_out.pc,
    instr:  if_out.instr,
    exc:    if_out.exc
};
logic br;
pipeline_register #(if_id_t, IFDEFAULT) if_id_reg (
    .clk   (clk),
    .rst   (reset),
    .flush (br | flush_til_exu | flush_til_lsu | flush_til_wbu),
    .stall (ex_stall | ls_stall | hdu_stall),
    .din   (if_id_in),
    .dout  (if_id_out)
);
/* IDU */
id_out_t id_out;
instr_decode_unit idu_inst (
    .in ('{
        pc:    if_id_out.pc,
        instr: if_id_out.instr
    }),
    .priv(priv),
    .out(id_out)
);
/* ID-EX Register */
id_ex_t id_ex_in, id_ex_out;
assign id_ex_in = '{
    rs1:    id_out.rs1,
    rs2:    id_out.rs2,
    imm:    id_out.imm,
    pc:     if_id_out.pc,
    ex_op:  id_out.ex_op,
    ls_op:  id_out.ls_op,
    wb_op:  id_out.wb_op,
    exc:    if_id_out.exc.present ? if_id_out.exc : id_out.exc,
    exc_op: id_out.exc_op,
    instr:  if_id_out.instr,
    trap:   id_out.trap
};
pipeline_register #(id_ex_t, IDDEFAULT) id_ex_reg (
    .clk  (clk),
    .rst  (reset),
    .flush(br | flush_til_exu | flush_til_lsu | flush_til_wbu),
    .stall(ex_stall | ls_stall | hdu_stall),
    .din  (id_ex_in),
    .dout (id_ex_out)
);
/* EXU */
ex_out_t ex_out;
fwd_t fwd1, fwd2;
br_req_t br_req;
execution_unit exu_inst (
  /* Clock */
  .clk        (clk),
  .rst        (reset),
  /* Input */
  .in         ('{
      rs1:   id_ex_out.rs1,
      rs2:   id_ex_out.rs2,
      imm:   id_ex_out.imm,
      pc:    id_ex_out.pc,
      ex_op: id_ex_out.ex_op
  }),
  /* Read Register File */
  .rbus_req   (rf_rbus_req),
  .rbus_resp  (rf_rbus_resp),
  /* Read CSR File */
  .csrbus_req (csr_rbus_req),
  .csrbus_resp(csr_rbus_resp),
  /* Receive Forwarding */
  .fwd1       (fwd1),
  .fwd2       (fwd2),
  /* Signal Stall */
  .stall      (ex_stall),
  /* Branch Request */
  .br_req     (br_req),
  /* Output */
  .out        (ex_out)
);

/* EX-LS Register */
ex_ls_t ex_ls_in, ex_ls_out;
assign ex_ls_in = '{
    ls_addr:     ex_out.ls_addr,
    ls_data:     ex_out.ls_data,
    ls_op:       id_ex_out.ls_op,
    wb_data_rf:  ex_out.wb_data_rf,
    wb_data_csr: ex_out.wb_data_csr,
    wb_op:       id_ex_out.wb_op,
    exc:         id_ex_out.exc.present ? id_ex_out.exc : ex_out.exc,
    exc_op:      id_ex_out.exc_op,
    pc:          id_ex_out.pc,
    instr:       id_ex_out.instr,
    trap:        id_ex_out.trap
};
pipeline_register #(ex_ls_t, EXDEFAULT) ex_ls_reg (
    .clk  (clk),
    .rst  (reset),
    .flush(hdu_stall & !ls_stall // flush after the load / store request starts
           | flush_til_lsu
           | flush_til_wbu
           | ex_stall),
    .stall(ls_stall),
    .din  (ex_ls_in),
    .dout (ex_ls_out)
);
/* LSU */
ls_out_t ls_out;
load_store_unit lsu_inst (
    .in     ('{
        ls_addr: ex_ls_out.ls_addr,
        ls_data: ex_ls_out.ls_data,
        ls_op:   ex_ls_out.ls_op
    }),
    .dreq   (dreq),
    .dresp  (dresp),
    .stall  (ls_stall),
    .out    (ls_out)
);

/* LS-WB Register */
ls_wb_t ls_wb_in, ls_wb_out;
assign ls_wb_in = '{
    wb_data_rf:  ls_out.lflag ? ls_out.ldata : ex_ls_out.wb_data_rf,
    wb_data_csr: ex_ls_out.wb_data_csr,
    wb_op:       ex_ls_out.wb_op,
    exc:         ex_ls_out.exc.present ? ex_ls_out.exc : ls_out.exc,
    exc_op:      ex_ls_out.exc_op,
    pc:          ex_ls_out.pc,
    instr:       ex_ls_out.instr,
    skip:        ls_out.skip,
    trap:        ex_ls_out.trap
};
pipeline_register #(ls_wb_t, LSDEFAULT) ls_wb_reg (
    .clk  (clk),
    .rst  (reset),
    .flush(flush_til_wbu | ls_stall),
    .stall(1'b0),
    .din  (ls_wb_in),
    .dout (ls_wb_out)
);
/* WBU */
wb_out_t wb_out;
write_back_unit wbu_inst (
  .in         ('{
      wb_data_rf:  ls_wb_out.wb_data_rf,
      wb_data_csr: ls_wb_out.wb_data_csr,
      wb_op:       ls_wb_out.wb_op
  }),
  .rwbus_req  (rf_wbus_req),
  .csrwbus_req(csr_wbus_req),
  .out        (wb_out)
);

/* WB-CMT Register */
wb_cmt_t wb_cmt_in, wb_cmt_out;
assign wb_cmt_in = '{
    exc:   ls_wb_out.exc,
    exc_op:ls_wb_out.exc_op,
    pc:    ls_wb_out.pc,
    instr: ls_wb_out.instr,
    wen:   wb_out.wen,
    wdest: wb_out.wdest,
    wdata: wb_out.wdata,
    skip:  ls_wb_out.skip,
    trap:  ls_wb_out.trap
};
pipeline_register #(wb_cmt_t, WBDEFAULT) wb_cmt_reg (
    .clk  (clk),
    .rst  (reset),
    .flush(1'b0),
    .stall(1'b0),
    .din  (wb_cmt_in),
    .dout (wb_cmt_out)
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
logic hdu_stall;
hazard_detection_unit hdu_inst (
  .id_ex(id_ex_out),
  .ex_ls(ex_ls_out),
  .ls_wb(ls_wb_out),
  .stall(hdu_stall)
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

/* Exception Unit */
exception_unit exc_inst (
  .exc_op       (wb_cmt_in.exc_op),
  .ex_eout      (ex_ls_in.exc),
  .ls_eout      (ls_wb_in.exc),
  .wb_eout      (wb_cmt_in.exc),
  .wb_pc_out    (wb_cmt_in.pc),
  .priv         (priv),
  .csr_trap_rbus(csr_trap_rbus),
  .csr_trap_wbus(csr_trap_wbus),
  .flush_til_exu(flush_til_exu),
  .flush_til_lsu(flush_til_lsu),
  .flush_til_wbu(flush_til_wbu),
  .nxt_pc       (trap_dst),
  .rd_pc        (take_trap)
);

/************************************************ CPU Core Implementation End */

`ifdef VERILATOR

u64 cycleCnt = 0;
u64 instrCnt = 0;
always_ff @(posedge clk) begin
  cycleCnt <= cycleCnt + 1;
  if (wb_cmt_out.pc != '0) begin
    instrCnt <= instrCnt + 1;
  end
end
DifftestInstrCommit DifftestInstrCommit (
    .clock   (clk),
    .coreid  (0),
    .index   (0),
    .valid   (wb_cmt_out.pc != '0),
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
    .mepc          ({csr_inst.mepc, 1'b0}),
    .sepc          ({csr_inst.sepc, 1'b0}),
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
