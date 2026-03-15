`ifndef IMPL_COMMON_SV
`define IMPL_COMMON_SV

`ifdef VERILATOR
`include "include/common.sv"
`endif

package core_common;

typedef common::u32 instr_t;
parameter instr_t NOP = 32'h00000013;

/**
 * Sign extend the input bits to the desired width.
 */
`define SGNEXT(bits, old_size, new_size) \
  { {(new_size - old_size){bits[old_size - 1]}}, bits[old_size - 1 : 0] }
/**
 * Get the absolute value of the input bits.
 */
`define ABS(bits) \
  ($signed(bits) < 0 ? -bits : bits)

typedef enum common::u4 {
  ALU_ADD,
  ALU_SUB,
  ALU_XOR,
  ALU_OR,
  ALU_AND,
  ALU_MUL,
  ALU_DIV,
  ALU_REM,
  ALU_DIVU, // usigned version
  ALU_REMU // unsigned version
} alu_op_t;
/**
 * Forward indication flag.
 */
typedef enum common::u2 {
  FWD_NONE = 2'b00,
  FWD_MEM = 2'b01,
  FWD_WB = 2'b10
} fwd_flag_t;

/* Inter-Pipline Registers */
/**
 * Output from the instruction fetch unit.
 */
typedef struct packed {
  /* For IDU */
  common::addr_t pc;
  instr_t instr;
} if_out_t;
typedef if_out_t id_in_t;
/**
 * Output from the instruction decode unit.
 */
typedef struct packed {
  /* For EXU */
  common::word_t data1, data2;
  alu_op_t alu_op;
  logic word_op;
  /* For LSU */
  logic wmem, lmem;
  /* For WBU */
  logic wreg;
  common::creg_addr_t rd;
  /* For FU */
  common::creg_addr_t rs1, rs2;
  /* For Test Suite */
  instr_t instr;
  common::addr_t pc;
  logic trap;
  logic wen;
} id_out_t;
typedef id_out_t ex_in_t;
/**
 * Output from the execution unit.
 */
typedef struct packed {
  /* For LSU */
  common::word_t data;
  logic wmem, lmem;
  common::u3 mem_size;
  common::word_t mem_data;
  /* For WBU */
  logic wreg;
  common::creg_addr_t rd;
  /* For FU */
  common::creg_addr_t rs1, rs2;
  /* For Test Suite */
  common::addr_t pc;
  instr_t instr;
  logic trap;
  logic wen;
  common::u8 wdest;
  common::word_t wdata;
} ex_out_t;
typedef ex_out_t ls_in_t;
/**
 * Output from the load / store unit.
 */
typedef struct packed {
  /* For WBU */
  common::word_t data;
  logic wreg;
  common::creg_addr_t rd;
  /* For FU */
  common::creg_addr_t rs1, rs2;
  /* For Test Suite */
  common::addr_t pc;
  instr_t instr;
  logic trap;
  logic wen;
  common::u8 wdest;
  common::word_t wdata;
} ls_out_t;
typedef ls_out_t wb_in_t;
/**
 * Output from the write back unit.
 */
typedef struct packed {
  /* For Test Suite */
  common::addr_t pc;
  instr_t instr;
  logic trap;
  logic wen;
  common::u8 wdest;
  common::word_t wdata;
} wb_out_t;
typedef wb_out_t cmt_in_t;

/* Register File Buses */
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
/* Forwarding Info */
typedef struct packed {
  common::creg_addr_t rs;
  common::word_t data;
} fwd_t;

/* Defaults for Flushing */
localparam if_out_t IFDEFAULT = '{
  pc: 64'b0,
  instr: NOP
};
localparam id_out_t IDDEFAULT = '{
  data1:     '0,
  data2:     '0,
  alu_op:    ALU_ADD,
  word_op:   '0,
  wmem:      '0,
  lmem:      '0,
  wreg:      '0,
  rd:        '0,
  rs1:       '0,
  rs2:       '0,
  instr:     NOP,
  pc:        '0,
  trap:      '0,
  wen:       '0
};
localparam ex_out_t EXDEFAULT = '{
  data:     '0,
  wmem:     '0,
  lmem:     '0,
  mem_size: '0,
  mem_data: '0,
  wreg:     '0,
  rd:       '0,
  rs1:      '0,
  rs2:      '0,
  pc:       '0,
  instr:    NOP,
  trap:     '0,
  wen:      '0,
  wdest:    '0,
  wdata:    '0
};
localparam ls_out_t LSDEFAULT = '{
  data:   '0,
  wreg:   '0,
  rd:     '0,
  rs1:    '0,
  rs2:    '0,
  pc:     '0,
  instr:  '0,
  trap:   '0,
  wen:    '0,
  wdest:  '0,
  wdata:  '0
};
localparam wb_out_t WBDEFAULT = '{
  pc:     '0,
  instr:  NOP,
  trap:   '0,
  wen:    '0,
  wdest:  '0,
  wdata:  '0
};

endpackage

`endif

