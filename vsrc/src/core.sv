`ifndef __CORE_SV
`define __CORE_SV

`ifdef VERILATOR
`include "include/common.sv"
`endif
`include "include/core/core_common_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/frontend.sv"
`include "src/backend.sv"

module core import common::*;(
	input  logic       clk, reset,
	output ibus_req_t  ireq,
	input  ibus_resp_t iresp,
	output dbus_req_t  dreq,
	input  dbus_resp_t dresp,
	input  logic       trint, swint, exint
);

/*************************************************** CPU Implementation Begin */

core_common_pkg::decode_packet_t decode_packet;
logic decode_packet_valid, decode_packet_ack;
logic backend_busy;

logic trace_commit_valid;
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

assign trace_trap_valid = trace_commit_valid &&
	trace_commit_instr_word == TEST_END_INSTR;

frontend frontend_inst(
	.clk(clk),
	.rst(reset),
	.ibus_req(ireq),
	.ibus_resp(iresp),
	.decode_packet(decode_packet),
	.ready(decode_packet_valid),
	.ack(decode_packet_ack)
);

backend backend_inst(
	.clk(clk),
	.rst(reset),
	.dbus_resp(dresp),
	.dbus_req(dreq),
	.nxt_decode_packet(decode_packet),
	.nxt_decode_packet_valid(decode_packet_valid),
	.nxt_decode_packet_ack(decode_packet_ack),
	.busy(backend_busy)
);

logic unused_core_inputs;
assign unused_core_inputs = &{1'b0, trint, swint, exint, backend_busy, 1'b0};

always_ff @(posedge clk) begin : difftest_trace_driver
	if (reset) begin
		trace_commit_valid <= 1'b0;
		trace_commit_pc <= '0;
		trace_commit_instr_word <= '0;
		trace_commit_wen <= 1'b0;
		trace_commit_wdest <= '0;
		trace_commit_wdata <= '0;
		trace_cycle_cnt <= '0;
		trace_instr_cnt <= '0;
		for (int i = 0; i < 32; i++)
			trace_gpr[i] <= '0;
	end else begin
		trace_cycle_cnt <= trace_cycle_cnt + 64'd1;
		trace_instr_cnt <= trace_instr_cnt +
			(backend_inst.rob_head_ack ? 64'd1 : 64'd0);
		trace_commit_valid <= backend_inst.rob_head_ack;
		trace_commit_pc <= backend_inst.rob_head.pc;
		trace_commit_instr_word <= backend_inst.rob_head.instr_word;
		trace_commit_wen <= backend_inst.rob_head_ack &&
			backend_inst.rob_head.creg_dst.wen;
		trace_commit_wdest <= backend_inst.rob_head.creg_dst.rd;
		trace_commit_wdata <= backend_inst.rob_head.dst_data;
		trace_gpr[0] <= '0;
		for (int i = 1; i < 32; i++)
			trace_gpr[i] <= backend_inst.creg_file_inst.regs[i - 1];
		if (backend_inst.creg_wreq.en && backend_inst.creg_wreq.rd != '0)
			trace_gpr[backend_inst.creg_wreq.rd] <= backend_inst.creg_wreq.data;
		if (backend_inst.rob_head_ack &&
		    backend_inst.rob_head.creg_dst.wen &&
		    backend_inst.rob_head.creg_dst.rd != '0)
			trace_gpr[backend_inst.rob_head.creg_dst.rd] <=
				backend_inst.rob_head.dst_data;
		trace_gpr[0] <= '0;
	end
end

/* Log */
always_ff @(posedge clk) begin : log_driver
	core_log_pkg::file_log("core", $sformatf(
		"reset=%0b decode_valid=%0b decode_ack=%0b backend_busy=%0b trace_valid=%0b trace_pc=%016h trace_instr=%08h trace_wen=%0b trace_wdest=%0d trace_wdata=%016h\n",
		reset, decode_packet_valid, decode_packet_ack, backend_busy,
		trace_commit_valid, trace_commit_pc, trace_commit_instr_word,
		trace_commit_wen, trace_commit_wdest, trace_commit_wdata));
end

/***************************************************** CPU Implementation End */

`ifdef VERILATOR
	DifftestInstrCommit DifftestInstrCommit(
		.clock              (clk),
		.coreid             (0),
		.index              (0),
		.valid              (trace_commit_valid),
		.pc                 (trace_commit_pc),
		.instr              (trace_commit_instr_word),
		.skip               (0),
		.isRVC              (0),
		.scFailed           (0),
		.wen                (trace_commit_wen),
		.wdest              ({3'b0, trace_commit_wdest}),
		.wdata              (trace_commit_wdata)
	);

	DifftestArchIntRegState DifftestArchIntRegState (
		.clock              (clk),
		.coreid             (0),
		.gpr_0              (trace_gpr[0]),
		.gpr_1              (trace_gpr[1]),
		.gpr_2              (trace_gpr[2]),
		.gpr_3              (trace_gpr[3]),
		.gpr_4              (trace_gpr[4]),
		.gpr_5              (trace_gpr[5]),
		.gpr_6              (trace_gpr[6]),
		.gpr_7              (trace_gpr[7]),
		.gpr_8              (trace_gpr[8]),
		.gpr_9              (trace_gpr[9]),
		.gpr_10             (trace_gpr[10]),
		.gpr_11             (trace_gpr[11]),
		.gpr_12             (trace_gpr[12]),
		.gpr_13             (trace_gpr[13]),
		.gpr_14             (trace_gpr[14]),
		.gpr_15             (trace_gpr[15]),
		.gpr_16             (trace_gpr[16]),
		.gpr_17             (trace_gpr[17]),
		.gpr_18             (trace_gpr[18]),
		.gpr_19             (trace_gpr[19]),
		.gpr_20             (trace_gpr[20]),
		.gpr_21             (trace_gpr[21]),
		.gpr_22             (trace_gpr[22]),
		.gpr_23             (trace_gpr[23]),
		.gpr_24             (trace_gpr[24]),
		.gpr_25             (trace_gpr[25]),
		.gpr_26             (trace_gpr[26]),
		.gpr_27             (trace_gpr[27]),
		.gpr_28             (trace_gpr[28]),
		.gpr_29             (trace_gpr[29]),
		.gpr_30             (trace_gpr[30]),
		.gpr_31             (trace_gpr[31])
	);

    DifftestTrapEvent DifftestTrapEvent(
		.clock              (clk),
		.coreid             (0),
		.valid              (trace_trap_valid),
		.code               (0),
		.pc                 (trace_commit_pc),
		.cycleCnt           (trace_cycle_cnt),
		.instrCnt           (trace_instr_cnt)
	);

	DifftestCSRState DifftestCSRState(
		.clock              (clk),
		.coreid             (0),
		.priviledgeMode     (3),
		.mstatus            (0),
		.sstatus            (0 /* mstatus & SSTATUS_MASK */),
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
