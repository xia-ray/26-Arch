`ifndef IMPL_COMMON_SV
`define IMPL_COMMON_SV

`ifdef VERILATOR
`include "include/common.sv"
`endif

typedef common::u32 instr_t;
parameter instr_t NOP = 32'h00000013;

/**
 * Sign extend the input bits to the desired width.
 */
`define SGNEXT(bits, old_size, new_size) \
  { {(new_size - old_size){bits[old_size - 1]}}, bits[old_size - 1 : 0] }

/**
 * Instruction format: S, B, R, I, U, J.
 *
 * The word instructions are indicated by a seperate flag.
 */
typedef enum common::u3 {
  INSTR_NONE = 0,
  INSTR_S,
  INSTR_B,
  INSTR_R,
  INSTR_I,
  INSTR_U,
  INSTR_J
} instr_fmt_t;
typedef enum common::u3 {
  ALU_NONE = 0,
  ALU_ADD,
  ALU_SUB,
  ALU_XOR,
  ALU_OR,
  ALU_AND,
  ALU_MUL,
  ALU_DIV
} alu_op_t;
/**
 * Forward indication flag.
 */
typedef enum common::u2 {
  FORWARD_NONE = 2'b00,
  FORWARD_MEM = 2'b01,
  FORWARD_WB = 2'b10
} forward_flag_t;
/**
 * Whether to use the data from the EXU or the LSU.
 */
typedef enum logic {
  FROM_EXU,
  FROM_LSU
} reg_src_t;

/* Inter-Pipline Registers */
/**
 * Output from the instruction fetch unit.
 */
typedef struct packed {
  common::addr_t pc;
  instr_t instr;
} if_res_t;
typedef if_res_t id_req_t;
/**
 * Output from the instruction decode unit.
 */
typedef struct packed {
  /* Instruction Info */
  instr_fmt_t instr_fmt;
  common::u3 funct3;
  common::u7 funct7;
  /* Data */
  common::creg_addr_t rs1_addr, rs2_addr, rd_addr;
  common::word_t rs1, rs2;
  common::addr_t pc;
  common::word_t imm;
  logic op1_pc, op2_imm;
  /* Operation */
  alu_op_t alu_op;
  logic word;
  /* Metadata */
  instr_t instr;
} id_res_t;
typedef id_res_t ex_req_t;
/**
 * Output from the execution unit.
 */
typedef struct packed {
  common::word_t data;
  /* To Register */
  logic to_reg;
  common::creg_addr_t reg_addr;
  /* Ram Operation */
  logic ram_r, ram_w;
  common::u3 ram_size;
  common::word_t ram_w_data;
  /* MetaData */
  common::addr_t pc;
  instr_t instr;
} ex_res_t;
typedef ex_res_t ls_req_t;
/**
 * Output from the load / store unit.
 */
typedef struct packed {
  common::word_t data;
  logic en;
  common::creg_addr_t reg_dst;
  /* MetaData */
  common::addr_t pc;
  instr_t instr;
} ls_res_t;
typedef ls_res_t wb_req_t;

typedef struct packed {
  common::creg_addr_t addr1, addr2;
} rrbus_req_t;
typedef struct packed {
  common::word_t data1, data2;
} rrbus_resp_t;
typedef struct packed {
  logic en;
  common::word_t data;
  common::creg_addr_t addr;
} rwbus_req_t;

/* Defaults for Flushing */
localparam if_res_t IF_BUBBLE = '{
  pc: 64'b0, 
  instr: NOP // 32'h00000013 [cite: 30]
};
localparam id_res_t ID_BUBBLE = '{
  instr_fmt: INSTR_I, // [cite: 33]
  alu_op:    ALU_ADD, // [cite: 34]
  rd_addr:   5'b0,    // Harmlessly targets x0
  default:   '0
};
localparam ex_res_t EX_BUBBLE = '{
  to_reg: 1'b0, // Disable write-back
  ram_r:  1'b0, // Disable RAM reads
  ram_w:  1'b0, // Disable RAM writes
  default: '0
};
localparam ls_res_t LS_BUBBLE = '{
  en: 1'b0,
  default: '0
};

`endif

