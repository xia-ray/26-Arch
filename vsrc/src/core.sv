`ifndef __CORE_SV
`define __CORE_SV

`ifdef VERILATOR
`include "include/common.sv"
`endif

module core import common::*;(
	/* Clock & Rest Pin */ input  logic       clk, reset,
	/* Instruction Request */ output ibus_req_t  ireq,
	/* Instruction Result */ input  ibus_resp_t iresp,
	/* Data Request */ output dbus_req_t  dreq,
	/* Data Result */ input  dbus_resp_t dresp,
	/* Logical Pins */ input  logic       trint, swint, exint
);

/* CPU Core Implementation Begin **********************************************/

/* Type Definitions */
typedef u1 bool;
typedef u32 instr_t;

/* PC */
static addr_t pc;
/**
 * Update program counter.
 */
always_ff @(posedge clk ) begin
	if (reset) pc <= PCINIT;
	else if (iresp.data_ok) pc <= pc + 4;
end
/* Link pc to pins for fetching instructions. */
assign ireq.addr = pc;
assign ireq.valid = ~reset;

/* ALU */
/* Type Definitions */
/**
 * The arithmetic operation type.
 *
 * The codes are designed in a way that they are directly conparible to
 * `{instr[30], funct3}`.
 */
typedef enum u4 {
	ADD = 4'b0000,
	SUB = 4'b1000,
	SLL = 4'b0001,
	SLT = 4'b0010,
	SLTU= 4'b0011,
	XOR = 4'b0100,
	SRL = 4'b0101,
	SRA = 4'b1101,
	OR  = 4'b0110,
	AND = 4'b0111
} arithmetic_op_t;
/* Inputs */
arithmetic_op_t arithmetic_op;
bool is_word;
word_t in1, in2;
/* Outputs */
word_t out;
/* Combination Logic */
always_comb begin
	arith_t op1, op2, res;
	op1 = {1'b0, in1};
	op2 = {1'b0, in2};
	case(arithmetic_op)
		ADD: res = op1 + op2;
		SUB: res = op1 - op2;
		OR : res = op1 | op2;
		AND: res = op1 & op2;
		XOR: res = op1 ^ op2;
		default: res = 65'b0;
	endcase
	if (is_word) out = {{32{res[31]}}, res[31:0]};
	else out = res[63:0];
end

/* Register File */
word_t regs[31:0];
u5 reg_addr;
word_t reg_data;
bool reg_w;
always_ff @(posedge clk) begin
    // Use <= for sequential logic. We don't touch reg_w here!
	if (reg_w && (reg_addr != 5'b0)) regs[reg_addr] <= reg_data; 
end

/* Decoder */
/* Inputs */
bool instr_valid;
instr_t instr;
always_comb begin
	instr_valid = iresp.addr_ok & iresp.data_ok;
	if (instr_valid) instr = iresp.data;
	else instr = 0;
end
/* Outputs */
u5 rs1, rs2;
u3 funct3;
u7 funct7;
u5 rd;
u7 opcode;
u12 s_imm;
u11 b_imm;
u12 i_imm;
u20 u_imm;
u20 j_imm;
bool is_trap;
/* Logic */
assign rs1 = instr[19:15];
assign rs2 = instr[24:20];
assign funct3 = instr[14:12];
assign funct7 = instr[31:25];
assign rd = instr[11:7];
assign opcode = instr[6:0];
assign s_imm = {instr[31:25], instr[11:7]};
assign b_imm = {instr[30:25], instr[11:8], 1'b0};
assign i_imm = instr[31:20];
assign u_imm = instr[31:12];
assign j_imm = {instr[19:12], 1'b0, instr[30:21], 1'b0};

assign reg_data = out;
always_comb begin
    // 1. MANDATORY DEFAULTS: Prevents latches!
    reg_w = 1'b0;
    is_word = 1'b0;
    reg_addr = rd; // Destination is rd!
    arithmetic_op = ADD;
		is_trap = 1'b0;
    
    // Read registers, forcing x0 to be 0
    in1 = (rs1 == 5'b0) ? 64'b0 : regs[rs1];
    in2 = (rs2 == 5'b0) ? 64'b0 : regs[rs2];

    // 2. Decode logic
	case (opcode)
		/* R Type */
		7'b0110011: begin
			arithmetic_op = arithmetic_op_t'({instr[30], funct3});
			reg_w = 1'b1;
		end
		/* I Type */
		7'b0010011,
		7'b0000011,
		7'b1100111: begin
			in2 = {{52{i_imm[11]}}, i_imm}; // Sign extend
			arithmetic_op = arithmetic_op_t'({1'b0, funct3}); // Force modifier to 0
			reg_w = 1'b1;
		end
		/* I (Word) */
		7'b0011011: begin
			is_word = 1'b1;
			in2 = {{52{i_imm[11]}}, i_imm}; // Must sign-extend here too!
			arithmetic_op = arithmetic_op_t'({1'b0, funct3}); // Force modifier to 0
			reg_w = 1'b1;
		end
		/* R (Word) */
		7'b0111011: begin
			is_word = 1'b1;
			arithmetic_op = arithmetic_op_t'({instr[30], funct3});
			reg_w = 1'b1;
		end
		7'b1101011: begin
        is_trap = 1'b1;
    end
    default: ; 
	endcase
end

/* CPU Core Implementation End ************************************************/

/* Difftest Commit Register (Delays the commit by 1 cycle) */
bool cmt_valid;
addr_t cmt_pc;
instr_t cmt_instr;
bool cmt_wen;
u5 cmt_wdest;
word_t cmt_wdata;
bool cmt_trap;
u3   cmt_trap_code;

always_ff @(posedge clk) begin
	if (reset) begin
        cmt_valid <= 1'b0;
        cmt_trap  <= 1'b0;
    end else begin
        cmt_valid <= instr_valid;
        cmt_pc    <= pc;
        cmt_instr <= instr;
        cmt_wen   <= reg_w;
        cmt_wdest <= reg_addr;
        cmt_wdata <= reg_data;
				cmt_trap <= is_trap;
        // In RISC-V testing, the trap code (0 for success) is conventionally stored in register a0 (regs[10])
        cmt_trap_code <= regs[10][2:0];
    end
end

`ifdef VERILATOR
		DifftestInstrCommit DifftestInstrCommit(
		.clock              (clk),
		.coreid             (0),
		.index              (0),
		.valid              (cmt_valid),   // Delayed!
		.pc                 (cmt_pc),      // Delayed!
		.instr              (cmt_instr),   // Delayed!
		.skip               (0),
		.isRVC              (0),
		.scFailed           (0),
		.wen                (cmt_wen),     // Delayed!
		.wdest              ({3'b0, cmt_wdest}), // Delayed!
		.wdata              (cmt_wdata)    // Delayed!
	);

	DifftestArchIntRegState DifftestArchIntRegState (
		.clock              (clk),
		.coreid             (0),
		.gpr_0              (0),
		.gpr_1              (regs[1 ]),
		.gpr_2              (regs[2 ]),
		.gpr_3              (regs[3 ]),
		.gpr_4              (regs[4 ]),
		.gpr_5              (regs[5 ]),
		.gpr_6              (regs[6 ]),
		.gpr_7              (regs[7 ]),
		.gpr_8              (regs[8 ]),
		.gpr_9              (regs[9 ]),
		.gpr_10             (regs[10]),
		.gpr_11             (regs[11]),
		.gpr_12             (regs[12]),
		.gpr_13             (regs[13]),
		.gpr_14             (regs[14]),
		.gpr_15             (regs[15]),
		.gpr_16             (regs[16]),
		.gpr_17             (regs[17]),
		.gpr_18             (regs[18]),
		.gpr_19             (regs[19]),
		.gpr_20             (regs[20]),
		.gpr_21             (regs[21]),
		.gpr_22             (regs[22]),
		.gpr_23             (regs[23]),
		.gpr_24             (regs[24]),
		.gpr_25             (regs[25]),
		.gpr_26             (regs[26]),
		.gpr_27             (regs[27]),
		.gpr_28             (regs[28]),
		.gpr_29             (regs[29]),
		.gpr_30             (regs[30]),
		.gpr_31             (regs[31])
	);

	DifftestTrapEvent DifftestTrapEvent(
		.clock              (clk),
		.coreid             (0),
		.valid              (cmt_trap),       // Connect your new delayed signal
		.code               (cmt_trap_code),  // Connect the code
		.pc                 (cmt_pc),         // Send the PC where the trap occurred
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