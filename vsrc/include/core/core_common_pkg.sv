`ifndef CORE_COMMON_PKG_SV
`define CORE_COMMON_PKG_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`endif

import common::*;

package core_common_pkg;

  /* Types */
  typedef logic[31:0] instr_word_t;
  typedef logic[core_conf_pkg::ISSUE_WIDTH - 1 : 0] issue_idx_t;
  typedef logic[core_conf_pkg::ISSUE_WIDTH : 0] issue_size_t;
  typedef issue_size_t fuse_cnt_t;

  /* ALU Instruction */
  typedef enum logic [3:0] {
    ALU_NONE,
    ALU_XOR,
    ALU_OR,
    ALU_AND,
    ALU_ANDN,
    ALU_LT,
    ALU_GT,
    ALU_SL,
    ALU_SR,
    ALU_ADD,
    ALU_SUB
  } arith_e;
  typedef struct packed {
    arith_e arith;
    logic wd, sgn;
  } alu_instr_t;

  /* Multiplication Instruction */
  typedef enum logic {
    MUL_LOW,
    MUL_HIGH
  } mul_op_e;
  typedef struct packed {
    mul_op_e mul_op;
    logic wd, lhs_sgn, rhs_sgn;
  } mul_instr_t;

  /* Division Instruction */
  typedef enum logic {
    DIV_OP,
    REM_OP
  } div_op_e;
  typedef struct packed {
    div_op_e div_op;
    logic wd, sgn;
  } div_instr_t;

  /* Branch Instruction */
  typedef enum common::u3 {
    BR_BEQ,
    BR_BNE,
    BR_BLT,
    BR_BGE,
    BR_BLTU,
    BR_BGEU
  } br_type_e;
  typedef struct packed {
    logic predicted_taken;
    common::addr_t predicted_target;
  } pred_info_t;
  typedef struct packed {
    logic jmp, use_pc;
    logic is_call, is_ret;
    br_type_e br_type;
    pred_info_t pred_info;
  } br_instr_t;

  /* Load Store Instruction */
  typedef enum logic {
    LS_LOAD,
    LS_STORE
  } ls_type_e;
  typedef struct packed {
    ls_type_e ls_type;
    common::msize_t size;
    logic sgn;
  } ls_instr_t;

  /* Generic Instruction */
  typedef enum common::u3 {
    INSTR_ALU,
    INSTR_MUL,
    INSTR_DIV,
    INSTR_LS,
    INSTR_BR
  } instr_type_e;
  typedef `PACKED_UNION {
    alu_instr_t alu_instr;
    mul_instr_t mul_instr;
    div_instr_t div_instr;
    br_instr_t  br_instr;
    ls_instr_t  ls_instr;
  } instr_val_t;
  typedef struct packed {
    instr_type_e instr_type;
    instr_val_t  instr;
  } generic_instr_t;

  /* Core Register Path */
  typedef struct packed {
    common::creg_addr_t rs1, rs2;
    logic use_rs2;
    common::word_t imm;
  } creg_src_t;
  typedef struct packed {
    logic wen;
    common::creg_addr_t rd;
  } creg_dst_t;
  typedef struct packed {
    creg_src_t src;
    creg_dst_t dst;
  } creg_path_t;

  /* Instruction Packet */
  typedef struct packed {
    generic_instr_t generic_instr;
    creg_path_t reg_path;
    instr_word_t instr_word;
    instr_word_t fuse_head_instr_word;
    common::addr_t pc;
    fuse_cnt_t fuse_cnt;
  } fusion_packet_t;
  typedef fusion_packet_t instr_packet_t;

  /* Branch Packet*/
  typedef struct packed {
    logic pred_correct;
    logic take_branch;
    logic is_call, is_ret;
    common::addr_t origin, target;
  } br_packet_t;

  /* Control */
  typedef struct packed {
    common::addr_t pc;
  } flush_info_t;

endpackage

`endif
