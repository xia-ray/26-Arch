`ifndef CORE_PREG_SVH
`define CORE_PREG_SVH

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/ifu.svh"
`include "include/core/idu.svh"
`include "include/core/exu.svh"
`include "include/core/lsu.svh"
`include "include/core/wbu.svh"
`include "include/core/exc.svh"
`endif

import common::*;

typedef struct packed {
  logic valid, suppress;
} instr_state_t;

typedef struct packed {
  /* For IDU & CMT */
  addr_t pc;
  instr_t instr;
  /* For EXC */
  exc_t exc;
} if_id_t;

typedef struct packed {
  /* For EXU */
  creg_addr_t rs1;
  csr_addr_t rs2;
  word_t imm;
  addr_t pc; // also for CMT
  ex_op_t ex_op;
  /* For LSU */
  ls_op_t ls_op;
  /* For WBU */
  wb_op_t wb_op;
  /* For EXC */
  exc_t exc;
  exc_op_t exc_op;
  /* For CMT */
  instr_t instr;
  logic trap;
} id_ex_t;

typedef struct packed {
  /* For LSU */
  addr_t ls_addr;
  word_t ls_data;
  ls_op_t ls_op;
  /* For WBU */
  word_t wb_data_rf, wb_data_csr;
  wb_op_t wb_op;
  /* For EXC */
  exc_t exc;
  exc_op_t exc_op;
  /* For CMT */
  addr_t pc;
  instr_t instr;
  logic trap;
} ex_ls_t;

typedef struct packed {
  /* For WBU */
  word_t wb_data_rf, wb_data_csr;
  wb_op_t wb_op;
  /* For EXC */
  exc_t exc;
  exc_op_t exc_op;
  /* For CMT */
  addr_t pc;
  instr_t instr;
  logic skip;
  logic trap;
} ls_wb_t;

typedef struct packed {
  /* For EXC */
  exc_op_t exc_op;
  exc_t exc;
  /* For CMT */
  addr_t pc;
  instr_t instr;
  logic wen;
  u8 wdest;
  word_t wdata;
  logic skip;
  logic trap;
} wb_cmt_t;

/* Defaults for Flushing */
localparam if_id_t IFDEFAULT = '{
  pc:     64'b0,
  instr:  NOP,
  exc:    '0
};
localparam id_ex_t IDDEFAULT = '{
  rs1:        '0,
  rs2:        '0,
  imm:        '0,
  pc:         '0,
  ex_op:      '{
    dr_op:    '{
      use_imm:  '0,
      use_pc:   '0,
      use_csr:  '0
    },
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
  exc:        '0,
  exc_op:     '{
    ret:      '0,
    ret_type: RET_M
  },
  instr:      NOP,
  trap:       '0
};
localparam ex_ls_t EXDEFAULT = '{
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
  exc:        '0,
  exc_op:     '{
    ret:      '0,
    ret_type: RET_M
  },
  instr:      NOP,
  pc:         '0,
  trap:       '0
};
localparam ls_wb_t LSDEFAULT = '{
  wb_data_rf: '0,
  wb_data_csr:'0,
  wb_op:      '{
    rd:       '0,
    wcsr:     '0,
    csrd:     '0
  },
  exc:        '0,
  exc_op:     '{
    ret:      '0,
    ret_type: RET_M
  },
  instr:      NOP,
  pc:         '0,
  trap:       '0,
  skip:       '1
};
localparam wb_cmt_t WBDEFAULT = '{
  exc:    '0,
  exc_op:     '{
    ret:      '0,
    ret_type: RET_M
  },
  pc:     '0,
  instr:  NOP,
  trap:   '0,
  wen:    '0,
  wdest:  '0,
  wdata:  '0,
  skip:   '1
};

`endif
