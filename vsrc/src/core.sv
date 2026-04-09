`ifndef __CORE_SV
`define __CORE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

module core
  import common::*;
  import core_common::*;
(
    /* Clock & Rest Pin */
    input logic clk,
    reset,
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
csrrbus_req_t csrrbus_req;
csrrbus_resp_t csrrbus_resp;
csrwbus_req_t csrwbus_req;
csr_trap_rbus_t csr_trap_rbus;
csr_trap_wbus_t csr_trap_wbus;
csr_file csr_inst (
  .clk      (clk),
  .rst      (reset),
  .rbus_req (csrrbus_req),
  .rbus_resp(csrrbus_resp),
  .trap_rbus(csr_trap_rbus),
  .trap_wbus(csr_trap_wbus),
  .mret     (ls_wb_out.exc_op.ret),
  .wbus_req (csrwbus_req)
);
/* IFU */
if_out_t if_out;
logic if_except;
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
    .out          (if_out),
    .except       (if_except)
);
/* IF-ID Register */
id_in_t if_id_out;
logic if_id_e;
logic br;
pipeline_register #(if_out_t, IFDEFAULT) if_id_reg (
    .clk   (clk),
    .rst   (reset),
    .flush (br | flush_til_exu | flush_til_lsu | flush_til_wbu),
    .stall (ex_stall | ls_stall | hdu_stall),
    .din   (if_out),
    .ein   (if_except),
    .dout  (if_id_out),
    .eout  (if_id_e)
);
/* IDU */
id_out_t id_out;
logic id_except;
instr_decode_unit idu_inst (
    .in       (if_id_out),
    .out      (id_out),
    .except   (id_except)
);
/* ID-EX Register */
id_out_t id_ex_out;
logic id_ex_e;
pipeline_register #(id_out_t, IDDEFAULT) id_ex_reg (
    .clk  (clk),
    .rst  (reset),
    .flush(br | flush_til_exu | flush_til_lsu | flush_til_wbu),
    .stall(ex_stall | ls_stall | hdu_stall),
    .din  (id_out),
    .ein  (if_id_e | id_except),
    .dout (id_ex_out),
    .eout (id_ex_e)
);
/* EXU */
logic ex_freeze;
ex_out_t ex_out;
logic ex_except;
fwd_t fwd1, fwd2;
br_req_t br_req;
execution_unit exu_inst (
  /* Clock */
  .clk        (clk),
  .rst        (reset),
  /* Input */
  .in         (id_ex_out),
  /* Read Register File */
  .rbus_req   (rf_rbus_req),
  .rbus_resp  (rf_rbus_resp),
  /* Read CSR File */
  .csrbus_req (csrrbus_req),
  .csrbus_resp(csrrbus_resp),
  /* Receive Forwarding */
  .fwd1       (fwd1),
  .fwd2       (fwd2),
  /* Signal Stall */
  .stall      (ex_stall),
  /* Branch Request */
  .br_req     (br_req),
  /* Output */
  .out        (ex_out),
  .except     (ex_except)
);
/* EX-LS Register */
ex_out_t ex_ls_out;
logic ex_ls_e;
pipeline_register #(ex_out_t, EXDEFAULT) ex_ls_reg (
    .clk  (clk),
    .rst  (reset),
    .flush(hdu_stall & !ls_stall // flush after the load / store request starts
           | flush_til_lsu
           | flush_til_wbu),
    .stall(ls_stall),
    .din  (ex_out),
    .ein  (id_ex_e | ex_except),
    .dout (ex_ls_out),
    .eout (ex_ls_e)
);
/* LSU */
ls_out_t ls_out;
logic ls_except;
load_store_unit lsu_inst (
    .in     (ex_ls_out),
    .dreq   (dreq),
    .dresp  (dresp),
    .stall  (ls_stall),
    .out    (ls_out),
    .except (ls_except)
);
/* LS-WB Register */
ls_out_t ls_wb_out;
logic ls_wb_e;
pipeline_register #(ls_out_t, LSDEFAULT) ls_wb_reg (
    .clk  (clk),
    .rst  (reset),
    .flush(flush_til_wbu),
    .stall(1'b0),
    .din  (ls_out),
    .ein  (ex_ls_e | ls_except),
    .dout (ls_wb_out),
    .eout (ls_wb_e)
);
/* WBU */
wb_out_t wb_out;
logic wb_except;
write_back_unit wbu_inst (
  .in         (ls_wb_out),
  .rwbus_req  (rf_wbus_req),
  .csrwbus_req(csrwbus_req),
  .out        (wb_out),
  .except     (wb_except)
);
/* WB-CMT Register */
wb_out_t wb_cmt_out;
logic wb_cmt_e;
pipeline_register #(wb_out_t, WBDEFAULT) wb_cmt_reg (
    .clk  (clk),
    .rst  (reset),
    .flush(1'b0),
    .stall(1'b0),
    .din  (wb_out),
    .ein  (ls_wb_e | wb_except),
    .dout (wb_cmt_out),
    .eout (wb_cmt_e)
);

/* FU */
forward_unit fu_inst (
  .ex_in(id_ex_out),
  .ls_in(ex_ls_out),
  .wb_in(ls_wb_out),
  .fwd1(fwd1),
  .fwd2(fwd2)
);

/* HDU */
logic hdu_stall;
hazard_detection_unit hdu_inst (
  .ex_in(id_ex_out),
  .ls_in(ex_ls_out),
  .wb_in(ls_wb_out),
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
  .exc_op       (ls_wb_out.exc_op),
  .ex_eout      (ex_ls_e),
  .ls_eout      (ls_wb_e),
  .wb_eout      (wb_cmt_e),
  .wb_pc_out    (wb_cmt_out.pc),
  .csr_trap_rbus(csr_trap_rbus),
  .csr_trap_wbus(csr_trap_wbus),
  .flush_til_exu(flush_til_exu),
  .flush_til_lsu(flush_til_lsu),
  .flush_til_wbu(flush_til_wbu),
  .nxt_pc       (trap_dst),
  .rd_pc        (take_trap)
);

always_comb begin: catch
if (wb_cmt_e && (wb_cmt_out.pc != '0))
  $fatal(
    1,
    "CPU Exception at pc: %x, instr: %x",
    wb_cmt_out.pc,
    wb_cmt_out.instr
  );
end

/************************************************ CPU Core Implementation End */

`ifdef VERILATOR

u64 cycleCnt = 0;
u64 instrCnt = 0;
always_ff @(posedge clk) begin
  cycleCnt <= cycleCnt + 1;
  if (wb_cmt_out.pc != '0) begin
    instrCnt <= instrCnt + 1;
    //if (wb_cmt_e) begin
    //  $info("Instruction: %x at pc: %x finised with error.",
    //        wb_cmt_out.instr,
    //        wb_cmt_out.pc
    //  );
    //end else begin
    //  $info("Instruction: %x at pc: %x finised.",
    //        wb_cmt_out.instr,
    //        wb_cmt_out.pc
    //  );
    //end
  end
end
DifftestInstrCommit DifftestInstrCommit (
    .clock   (clk),
    .coreid  (0),
    .index   (0),
    .valid   ((wb_cmt_out.pc != '0) && !wb_cmt_e),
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
    .priviledgeMode(3), // 3 = Machine Mode (M-Mode)
    .mstatus       ({51'b0, csr_inst.mstatus_12_11, 3'b0, csr_inst.mstatus_7,
                     3'b0, csr_inst.mstatus_3, 3'b0}),
    .sstatus       (0),
    .mepc          ({csr_inst.mepc, 1'b0}),
    .sepc          (0),
    .mtval         (csr_inst.mtval),
    .stval         (0),
    .mtvec         (csr_inst.mtvec),
    .stvec         (0),
    .mcause        (0), 
    .scause        (0),
    .satp          (csr_inst.satp),
    .mip           (csr_inst.mip),
    .mie           (csr_inst.mie),
    .mscratch      (csr_inst.mscratch),
    .sscratch      (0),
    .mideleg       (0),
    .medeleg       (0)
);
`endif
endmodule
`endif
