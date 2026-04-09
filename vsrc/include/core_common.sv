`ifndef IMPL_COMMON_SV
`define IMPL_COMMON_SV

`ifdef VERILATOR
`include "include/common.sv"
`endif

package core_common;

import common::*;

typedef u32 instr_t;
parameter instr_t NOP = 32'h00000013;

/* EX */
typedef enum u4 {
  ARITH_SRC1, // pass operand1
  ARITH_ADD,
  ARITH_SUB,
  ARITH_XOR,
  ARITH_OR,
  ARITH_AND,
  ARITH_ANDN,
  ARITH_MUL,
  ARITH_DIV,
  ARITH_REM,
  ARITH_LT,
  ARITH_SL,
  ARITH_SR
} arith_op_t;
typedef struct packed {
  arith_op_t op;
  logic wd, sgn;
} alu_op_t;
typedef struct packed {
  /* For Data Resolution */
  logic use_imm;
  logic use_pc;
  logic use_csr;
  alu_op_t alu_op;
  br_op_t br_op;
} ex_op_t;
/* LS */
typedef enum u2 {
  LS_NONE = '0,
  LS_LOAD,
  LS_STORE
} ls_type_t;
typedef struct packed {
  ls_type_t ls_type;
  msize_t size;
  logic sgn;
} ls_op_t;
/* WB */
typedef struct packed {
  creg_addr_t rd;
  logic wcsr;
  csr_addr_t csrd;
} wb_op_t;
/* BR */
typedef enum u3 {
  BR_NONE,
  BR_JUMP,
  BR_BEQ,
  BR_BNE,
  BR_BLT,
  BR_BGE,
  BR_BLTU,
  BR_BGEU
} br_op_t;
/* CSR */
typedef logic[11:0] csr_addr_t;
/* Exception */
typedef struct {
  logic present;
  word_t cause;
  word_t val;
} except_t;
typedef struct packed {
  logic ret;
} exc_op_t;

/* Inter-Pipline Registers */
/**
 * Output from the instruction fetch unit.
 */
typedef struct packed {
  addr_t pc;
  instr_t instr;
} if_out_t;
typedef if_out_t id_in_t;
/**
 * Output from the instruction decode unit.
 */
typedef struct packed {
  /* For EXU */
  creg_addr_t rs1; // data
  csr_addr_t rs2; // data
  word_t imm; // data
  ex_op_t ex_op; // policy
  /* For LSU */
  ls_op_t ls_op; // policy
  /* For WBU */
  wb_op_t wb_op; // policy
  /* For EXC */
  exc_op_t exc_op;
  /* For Test Suite */
  instr_t instr;
  addr_t pc;
  logic trap;
} id_out_t;
typedef id_out_t ex_in_t;
/**
 * Output from the execution unit.
 */
typedef struct packed {
  /* For LSU */
  addr_t ls_addr; // data
  word_t ls_data; // data
  ls_op_t ls_op; // policy
  /* For WBU */
  word_t wb_data_rf, wb_data_csr; // data
  wb_op_t wb_op; // policy
  /* For EXC */
  exc_op_t exc_op;
  /* For Test Suite */
  instr_t instr;
  addr_t pc;
  logic trap;
  logic skip;
} ex_out_t;
typedef ex_out_t ls_in_t;
/**
 * Output from the load / store unit.
 */
typedef struct packed {
  /* For WBU */
  word_t wb_data_rf, wb_data_csr; // data
  wb_op_t wb_op; // policy
  /* For EXC */
  exc_op_t exc_op;
  /* For Test Suite */
  addr_t pc;
  instr_t instr;
  logic trap;
  logic skip;
} ls_out_t;
typedef ls_out_t wb_in_t;
/**
 * Output from the write back unit.
 */
typedef struct packed {
  /* For Test Suite */
  addr_t pc;
  instr_t instr;
  logic trap;
  logic wen;
  u8 wdest;
  word_t wdata;
  logic skip;
} wb_out_t;
typedef wb_out_t cmt_in_t;

/* Register File Buses */
typedef struct packed {
  creg_addr_t addr1, addr2;
} rrbus_req_t;
typedef struct packed {
  word_t data1, data2;
} rrbus_resp_t;
typedef struct packed {
  logic en;
  word_t data;
  creg_addr_t addr;
} rwbus_req_t;
/* Forwarding Info */
typedef struct packed {
  logic overwrite;
  word_t data;
} fwd_t;
/* Branch Request */
typedef struct packed {
  addr_t dst;
  word_t rdata1, rdata2;
  br_op_t op;
} br_req_t;
/* CSR File Bus */
typedef struct packed {
  csr_addr_t addr;
} csrrbus_req_t;
typedef struct packed {
  word_t data;
} csrrbus_resp_t;
typedef struct packed {
  logic en;
  word_t data;
  csr_addr_t addr;
} csrwbus_req_t;
typedef struct packed {
  word_t mtvec, mepc, mstatus, mie, mip;
} csr_trap_rbus_t;
typedef struct packed {
  addr_t pc;
  word_t cause;
  word_t tval;
  logic wen;
} csr_trap_wbus_t;

/* Defaults for Flushing */
localparam if_out_t IFDEFAULT = '{
  pc:     64'b0,
  instr:  NOP
};
localparam id_out_t IDDEFAULT = '{
  rs1:        '0,
  rs2:        '0,
  imm:        '0,
  ex_op:      '{
    use_imm:  '0,
    use_pc:   '0,
    use_csr:  '0,
    alu_op:   '{
      op:     ARITH_ADD,
      wd:     '0,
      sgn:    '0
    },
    br_op:    BR_NONE
  },
  ls_op:      '{
    ls_type:  LS_NONE,
    size:     MSIZE1,
    sgn:      0
  },
  wb_op:      '{
    rd:       '0,
    wcsr:     '0,
    csrd:     '0
  },
  exc_op:     '{
    ret:      '0
  },
  instr:      NOP,
  pc:         '0,
  trap:       '0
};
localparam ex_out_t EXDEFAULT = '{
  ls_addr:    '0,
  ls_data:    '0,
  ls_op:      '{
    ls_type:  LS_NONE,
    size:     MSIZE1,
    sgn:      '0
  },
  wb_data_rf: '0,
  wb_data_csr:'0,
  wb_op:      '{
    rd:       '0,
    wcsr:     '0,
    csrd:     '0
  },
  exc_op:     '{
    ret:      '0
  },
  instr:      NOP,
  pc:         '0,
  trap:       '0,
  skip:       '1
};
localparam ls_out_t LSDEFAULT = '{
  wb_data_rf: '0,
  wb_data_csr:'0,
  wb_op:      '{
    rd:       '0,
    wcsr:     '0,
    csrd:     '0
  },
  exc_op:     '{
    ret:      '0
  },
  instr:      NOP,
  pc:         '0,
  trap:       '0,
  skip:       '1
};
localparam wb_out_t WBDEFAULT = '{
  pc:     '0,
  instr:  NOP,
  trap:   '0,
  wen:    '0,
  wdest:  '0,
  wdata:  '0,
  skip:   '1
};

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

endpackage

`endif

