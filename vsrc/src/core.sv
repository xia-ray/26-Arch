`ifndef __CORE_SV
`define __CORE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`include "pc.sv"
`include "instr_fetch_unit.sv"
`include "pipeline_reg.sv"
`include "instr_decode_unit.sv"
`include "reg_file.sv"
`include "execution_unit.sv"
`include "forward_unit.sv"
`include "load_store_unit.sv"
`include "write_back_unit.sv"
`endif

module core import common::*;(
  /* Clock & Rest Pin */
	input logic clk, reset,
	/* IBus */
  output ibus_req_t ireq,
  input ibus_resp_t iresp,
	/* DBus */
  output dbus_req_t dreq,
  input dbus_resp_t dresp,
  input logic trint, swint, exint
);

/* CPU Core Implementation Begin **********************************************/
	/* Register Modules */
  /* PC */
	addr_t curr_pc, next_pc;
  pc pc_inst (
    .clk     (clk),
    .rst     (reset),
    .curr_pc (curr_pc),
    .next_pc (next_pc)
  );
  /* Register File */
	rrbus_req_t rf_rbus_req;
	rrbus_resp_t rf_rbus_res;
	rwbus_req_t rf_wbus_req;
  reg_file rf_inst (
    .clk      (clk),
    .rbus_req (rf_rbus_req),
    .rbus_res (rf_rbus_res),
    .wbus_req (rf_wbus_req)
  );
  /* Pipeline Registers */
	if_res_t if_id_din;
	id_req_t if_id_dout;
  pipeline_register #(if_res_t, IF_BUBBLE) if_id_reg (
    .clk   (clk),
    .rst   (reset),
    .flush (take_branch),
    .stall (1'b0), // no stall for now
    .din   (if_id_din),
    .dout  (if_id_dout)
  );
  logic id_ex_flush;
  id_res_t id_ex_din;
  ex_req_t id_ex_dout;
  pipeline_register #(id_res_t, ID_BUBBLE) id_ex_reg (
    .clk   (clk),
    .rst   (reset),
    .flush (take_branch),
    .stall (1'b0),
    .din   (id_ex_din),
    .dout  (id_ex_dout)
  );
  ex_res_t ex_ls_din;
  ls_req_t ex_ls_dout;
  pipeline_register #(ex_res_t, EX_BUBBLE) ex_ls_reg (
    .clk   (clk),
    .rst   (reset),
    .flush (1'b0),
    .stall (1'b0),
    .din   (ex_ls_din),
    .dout  (ex_ls_dout)
  );
  ls_res_t ls_wb_din;
  wb_req_t ls_wb_dout;
  pipeline_register #(ls_res_t, LS_BUBBLE) ls_wb_reg (
    .clk   (clk),
    .rst   (reset),
    .flush (1'b0),
    .stall (1'b0),
    .din   (ls_wb_din),
    .dout  (ls_wb_dout)
  );
	 
  /* Logic Modules */
  logic take_branch;
  addr_t branch_dst;
  forward_flag_t forward_1, forward_2;
  instr_fetch_unit ifu_inst (
    .curr_pc     (curr_pc),
    .next_pc     (next_pc),
    .ibus_req    (ireq),
    .ibus_res    (iresp),
    .take_branch (take_branch),
    .branch_pc   (branch_dst),
    .res         (if_id_din)
  );
  instr_decode_unit idu_inst (
    .req      (if_id_dout),
    .rbus_req (rf_rbus_req),
    .rbus_res (rf_rbus_res),
    .res      (id_ex_din)
  );
  execution_unit exu_inst (
    .req          (id_ex_dout),
    .forward_1    (forward_1),
    .forward_2    (forward_2),
    .ls_fwd_data (ex_ls_dout.data),
    .wb_fwd_data  (ls_wb_dout.data),
    .take_branch  (take_branch),
    .branch_addr  (branch_dst),
    .res          (ex_ls_din)
  );
  load_store_unit lsu_inst (
    .req   (ex_ls_dout),
    .dreq  (dreq),
    .dresp (dresp),
    .res   (ls_wb_din),
    .idle  () // not connected for now
  );
  write_back_unit wbu_inst (
    .req       (ls_wb_dout),
    .rwbus_req (rf_wbus_req)
  );
  /* Hazard Modules */
  forwarding_unit fwd_inst (
    .ex_req    (id_ex_dout), // The instruction currently in EX
    .ls_req    (ex_ls_dout), // The instruction currently in MEM
    .wb_req    (ls_wb_dout), // The instruction currently in WB
    .forward_1 (forward_1),
    .forward_2 (forward_2)
  );

/* CPU Core Implementation End ************************************************/

`ifdef VERILATOR
		DifftestInstrCommit DifftestInstrCommit(
		.clock              (clk),
		.coreid             (0),
		.index              (0),
		.valid              (ls_wb_dout.pc != 64'b0),
		.pc                 (ls_wb_dout.pc),
		.instr              (ls_wb_dout.instr),
		.skip               (0),
		.isRVC              (0),
		.scFailed           (0),
		.wen                (rf_wbus_req.en),
		.wdest              (rf_wbus_req.addr),
		.wdata              (rf_wbus_req.data)
	);

	DifftestArchIntRegState DifftestArchIntRegState (
		.clock              (clk),
		.coreid             (0),
		.gpr_0              (0),
		.gpr_1              (rf_inst.reg_data[1 ]),
		.gpr_2              (rf_inst.reg_data[2 ]),
		.gpr_3              (rf_inst.reg_data[3 ]),
		.gpr_4              (rf_inst.reg_data[4 ]),
		.gpr_5              (rf_inst.reg_data[5 ]),
		.gpr_6              (rf_inst.reg_data[6 ]),
		.gpr_7              (rf_inst.reg_data[7 ]),
		.gpr_8              (rf_inst.reg_data[8 ]),
		.gpr_9              (rf_inst.reg_data[9 ]),
		.gpr_10             (rf_inst.reg_data[10]),
		.gpr_11             (rf_inst.reg_data[11]),
		.gpr_12             (rf_inst.reg_data[12]),
		.gpr_13             (rf_inst.reg_data[13]),
		.gpr_14             (rf_inst.reg_data[14]),
		.gpr_15             (rf_inst.reg_data[15]),
		.gpr_16             (rf_inst.reg_data[16]),
		.gpr_17             (rf_inst.reg_data[17]),
		.gpr_18             (rf_inst.reg_data[18]),
		.gpr_19             (rf_inst.reg_data[19]),
		.gpr_20             (rf_inst.reg_data[20]),
		.gpr_21             (rf_inst.reg_data[21]),
		.gpr_22             (rf_inst.reg_data[22]),
		.gpr_23             (rf_inst.reg_data[23]),
		.gpr_24             (rf_inst.reg_data[24]),
		.gpr_25             (rf_inst.reg_data[25]),
		.gpr_26             (rf_inst.reg_data[26]),
		.gpr_27             (rf_inst.reg_data[27]),
		.gpr_28             (rf_inst.reg_data[28]),
		.gpr_29             (rf_inst.reg_data[29]),
		.gpr_30             (rf_inst.reg_data[30]),
		.gpr_31             (rf_inst.reg_data[31])
	);

	DifftestTrapEvent DifftestTrapEvent(
		.clock              (clk),
		.coreid             (0),
		.valid              (0),       // Connect your new delayed signal
		.code               (0),  // Connect the code
		.pc                 (0),         // Send the PC where the trap occurred
		.cycleCnt           (0),
		.instrCnt           (0)
	);

	DifftestCSRState DifftestCSRState(
		.clock              (clk),
		.coreid             (0),
		.priviledgeMode     (3),
		.mstatus            (0),
		.sstatus            (0 /* mstatus & 64'h800000030001e000 */),
		.mepc               (0),
		.sepc               (0),
		.mtval              (0),
		.stval              (0),
		.mtvec              (0),
		.stvec              (0),
		.mcause             (0),
		.scause             (0),
		.satp               (0),
		.mip                (0),
		.mie                (0),
		.mscratch           (0),
		.sscratch           (0),
		.mideleg            (0),
		.medeleg            (0)
	);
`endif
endmodule
`endif
