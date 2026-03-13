`ifndef __CORE_SV
`define __CORE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

module core
  import common::*;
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

  /* CPU Core Implementation Begin **********************************************/
  /* Register Modules */
  /* PC */
  addr_t curr_pc, next_pc;
  pc pc_inst (
      .clk    (clk),
      .rst    (reset),
      .curr_pc(curr_pc),
      .next_pc(next_pc)
  );
  /* Register File */
  rrbus_req_t  rf_rbus_req;
  rrbus_resp_t rf_rbus_resp;
  rwbus_req_t  rf_wbus_req;
  reg_file rf_inst (
      .clk     (clk),
      .rbus_req(rf_rbus_req),
      .rbus_resp(rf_rbus_resp),
      .wbus_req(rf_wbus_req)
  );
  /* IFU */
  instr_fetch_unit ifu_inst (
      /* PC */
      .curr_pc    (curr_pc),
      .next_pc    (next_pc),
      /* IBus */
      .ibus_req   (ireq),
      .ibus_resp  (iresp),
      /* Branch */
      .take_branch(1'b0),
      .branch_pc  ('0),
      .out        (),
      .except     ()
  );
  /* IF-ID Register */
  pipeline_register #(if_out_t, IFDEFAULT) if_id_reg (
      .clk   (clk),
      .rst   (reset),
      .flush (1'b0),
      .freeze(1'b0),
      .din   (ifu_inst.out),
      .ein   (ifu_inst.except),
      .dout  (),
      .eout  ()
  );
  /* IDU */
  instr_decode_unit idu_inst (
      .in       (if_id_reg.dout),
      .rbus_req (rf_rbus_req),
      .rbus_resp(rf_rbus_resp),
      .out      (),
      .except   ()
  );
  /* ID-EX Register */
  pipeline_register #(id_out_t, IDDEFAULT) id_ex_reg (
      .clk  (clk),
      .rst  (reset),
      .flush(1'b0),
      .freeze(1'b0),
      .din  (idu_inst.out),
      .ein  (if_id_reg.eout | idu_inst.except),
      .dout (),
      .eout ()
  );
  /* EXU */
  fwd_t fwd1, fwd2;
  execution_unit exu_inst (
      .in         (id_ex_reg.dout),
      .fwd1       (fwd1),
      .fwd2       (fwd2),
      .branch     (),
      .branch_dst (),
      .out        (),
      .except     ()
  );
  pipeline_register #(ex_out_t, EXDEFAULT) ex_ls_reg (
      .clk  (clk),
      .rst  (reset),
      .flush(1'b0),
      .freeze(1'b0),
      .din  (exu_inst.out),
      .ein  (id_ex_reg.eout | exu_inst.except),
      .dout (),
      .eout ()
  );
  /* LSU */
  load_store_unit lsu_inst (
      .in     (ex_ls_reg.dout),
      .dreq   (dreq),
      .dresp  (dresp),
      .out    (),
      .except ()
  );
  /* LS-WB Register */
  pipeline_register #(ls_out_t, LSDEFAULT) ls_wb_reg (
      .clk  (clk),
      .rst  (reset),
      .flush(1'b0),
      .freeze(1'b0),
      .din  (lsu_inst.out),
      .ein  (ex_ls_reg.eout | lsu_inst.except),
      .dout (),
      .eout ()
  );
  /* WBU */
  write_back_unit wbu_inst (
    .in       (ls_wb_reg.dout),
    .rwbus_req(rf_wbus_req),
    .out      (),
    .except   ()
  );
  /* WB-CMT Register */
  pipeline_register #(wb_out_t, WBDEFAULT) wb_cmt_reg (
      .clk  (clk),
      .rst  (reset),
      .flush(1'b0),
      .freeze(1'b0),
      .din  (wbu_inst.out),
      .ein  (ls_wb_reg.eout | wbu_inst.except),
      .dout (),
      .eout ()
  );

  /* FU */
  forward_unit fu_inst (
    .ex_in(exu_inst.in),
    .ls_in(lsu_inst.in),
    .wb_in(wbu_inst.in),
    .fwd1(fwd1),
    .fwd2(fwd2)
  );

  /* CPU Core Implementation End ************************************************/

`ifdef VERILATOR
  DifftestInstrCommit DifftestInstrCommit (
      .clock   (clk),
      .coreid  (0),
      .index   (0),
      .valid   (wb_cmt_reg.dout.pc != '0),
      .pc      (wb_cmt_reg.dout.pc),
      .instr   (wb_cmt_reg.dout.instr),
      .skip    (0),
      .isRVC   (0),
      .scFailed(0),
      .wen     (wb_cmt_reg.dout.wen),
      .wdest   (wb_cmt_reg.dout.wdest),
      .wdata   (wb_cmt_reg.dout.wdata)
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
      .valid   (wb_cmt_reg.dout.trap),
      .code    (rf_inst.reg_data[10][2:0]),
      .pc      (wb_cmt_reg.dout.pc),
      .cycleCnt(0),
      .instrCnt(0)
  );

  DifftestCSRState DifftestCSRState (
      .clock         (clk),
      .coreid        (0),
      .priviledgeMode(3),
      .mstatus       (0),
      .sstatus       (0  /* mstatus & 64'h800000030001e000 */),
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
