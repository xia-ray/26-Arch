`ifndef __IDU_SV
`define __IDU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

typedef enum common::u3 {
  INSTR_S,
  INSTR_B,
  INSTR_R,
  INSTR_I,
  INSTR_U,
  INSTR_J,
  INSTR_TRAP,
  INSTR_ERR
} itype_t;

module instr_decode_unit (
    /* Input */
    input id_in_t in,
    input priv_t priv,
    /* Output */
    output id_out_t out
);

  /* ----------------------------------------------------------------80-- */
  /* 1. Extract raw bits */
  /* ----------------------------------------------------------------80-- */
  u7  opcode;
  u3  funct3;
  u12 imm12;
  creg_addr_t rd;
  creg_addr_t rs1;
  creg_addr_t rs2;

  assign opcode = in.instr[6:0];
  assign funct3 = in.instr[14:12];
  assign imm12  = in.instr[31:20];
  assign rd     = in.instr[11:7];
  assign rs1    = in.instr[19:15];
  assign rs2    = in.instr[24:20];

  /* ----------------------------------------------------------------80-- */
  /* 2. Decode Table */
  /* ----------------------------------------------------------------80-- */
  typedef struct packed {
    itype_t    itype;
    logic      use_imm;
    logic      use_pc;
    logic      use_csr;
    br_op_t    br_op;
    arith_op_t alu_op;
    logic      alu_wd;
    logic      alu_sgn;
    ls_type_t  ls_type;
    msize_t    ls_size;
    logic      ls_sgn;
    logic      wb_wcsr;
    logic      exc_ret;
    logic      illegal;
  } decode_info_t;

  decode_info_t info;

  localparam decode_info_t DECODE_DEFAULT = '{
    itype:   INSTR_ERR,
    use_imm: 1'b0,
    use_pc:  1'b0,
    use_csr: 1'b0,
    br_op:   BR_NONE,
    alu_op:  ARITH_ADD,
    alu_wd:  1'b0,
    alu_sgn: 1'b0,
    ls_type: LS_NONE,
    ls_size: common::MSIZE1,
    ls_sgn:  1'b0,
    wb_wcsr: 1'b0,
    exc_ret: 1'b0,
    illegal: 1'b1
  };

  always_comb begin : decode_table
    casez ({imm12, funct3, opcode})
      //                                itype    imm  pc  csr br_op    alu_op      wd   sgn  ls_type   size    ls_sgn wcsr ret  ill
      // Arith I
      {12'b????????????, 3'b000, 7'b0010011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // addi
      {12'b000000??????, 3'b001, 7'b0010011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_SL,   1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // slli
      {12'b????????????, 3'b010, 7'b0010011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_LT,   1'b0, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // slti
      {12'b????????????, 3'b011, 7'b0010011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_LT,   1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // sltiu
      {12'b????????????, 3'b100, 7'b0010011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_XOR,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // xori
      {12'b000000??????, 3'b101, 7'b0010011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_SR,   1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // srli
      {12'b010000??????, 3'b101, 7'b0010011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_SR,   1'b0, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // srai
      {12'b????????????, 3'b110, 7'b0010011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_OR,   1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // ori
      {12'b????????????, 3'b111, 7'b0010011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_AND,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // andi

      // Arith I Word
      {12'b????????????, 3'b000, 7'b0011011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b1, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // addiw
      {12'b0000000?????, 3'b001, 7'b0011011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_SL,   1'b1, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // slliw
      {12'b0000000?????, 3'b101, 7'b0011011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_SR,   1'b1, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // srliw
      {12'b0100000?????, 3'b101, 7'b0011011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_SR,   1'b1, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // sraiw

      // Loads
      {12'b????????????, 3'b000, 7'b0000011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_LOAD,  MSIZE1, 1'b1, 1'b0, 1'b0, 1'b0}; // lb
      {12'b????????????, 3'b001, 7'b0000011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_LOAD,  MSIZE2, 1'b1, 1'b0, 1'b0, 1'b0}; // lh
      {12'b????????????, 3'b010, 7'b0000011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_LOAD,  MSIZE4, 1'b1, 1'b0, 1'b0, 1'b0}; // lw
      {12'b????????????, 3'b011, 7'b0000011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_LOAD,  MSIZE8, 1'b1, 1'b0, 1'b0, 1'b0}; // ld
      {12'b????????????, 3'b100, 7'b0000011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_LOAD,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // lbu
      {12'b????????????, 3'b101, 7'b0000011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_LOAD,  MSIZE2, 1'b0, 1'b0, 1'b0, 1'b0}; // lhu
      {12'b????????????, 3'b110, 7'b0000011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_LOAD,  MSIZE4, 1'b0, 1'b0, 1'b0, 1'b0}; // lwu

      // Stores
      {12'b????????????, 3'b000, 7'b0100011}: 
         info = '{INSTR_S, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_STORE, MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // sb
      {12'b????????????, 3'b001, 7'b0100011}: 
         info = '{INSTR_S, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_STORE, MSIZE2, 1'b0, 1'b0, 1'b0, 1'b0}; // sh
      {12'b????????????, 3'b010, 7'b0100011}: 
         info = '{INSTR_S, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_STORE, MSIZE4, 1'b0, 1'b0, 1'b0, 1'b0}; // sw
      {12'b????????????, 3'b011, 7'b0100011}: 
         info = '{INSTR_S, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_STORE, MSIZE8, 1'b0, 1'b0, 1'b0, 1'b0}; // sd

      // Arith R
      {12'b0000000?????, 3'b000, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // add
      {12'b0100000?????, 3'b000, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_SUB,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // sub
      {12'b0000000?????, 3'b001, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_SL,   1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // sll
      {12'b0000000?????, 3'b010, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_LT,   1'b0, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // slt
      {12'b0000000?????, 3'b011, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_LT,   1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // sltu
      {12'b0000000?????, 3'b100, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_XOR,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // xor
      {12'b0000000?????, 3'b101, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_SR,   1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // srl
      {12'b0100000?????, 3'b101, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_SR,   1'b0, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // sra
      {12'b0000000?????, 3'b110, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_OR,   1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // or
      {12'b0000000?????, 3'b111, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_AND,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // and

      // Arith R Word
      {12'b0000000?????, 3'b000, 7'b0111011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b1, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // addw
      {12'b0100000?????, 3'b000, 7'b0111011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_SUB,  1'b1, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // subw
      {12'b0000000?????, 3'b001, 7'b0111011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_SL,   1'b1, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // sllw
      {12'b0000000?????, 3'b101, 7'b0111011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_SR,   1'b1, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // srlw
      {12'b0100000?????, 3'b101, 7'b0111011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_SR,   1'b1, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // sraw

      // M-Extension
      {12'b0000001?????, 3'b000, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_MUL,  1'b0, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // mul
      {12'b0000001?????, 3'b100, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_DIV,  1'b0, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // div
      {12'b0000001?????, 3'b101, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_DIV,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // divu
      {12'b0000001?????, 3'b110, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_REM,  1'b0, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // rem
      {12'b0000001?????, 3'b111, 7'b0110011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_REM,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // remu
      {12'b0000001?????, 3'b000, 7'b0111011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_MUL,  1'b1, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // mulw
      {12'b0000001?????, 3'b100, 7'b0111011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_DIV,  1'b1, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // divw
      {12'b0000001?????, 3'b101, 7'b0111011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_DIV,  1'b1, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // divuw
      {12'b0000001?????, 3'b110, 7'b0111011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_REM,  1'b1, 1'b1, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // remw
      {12'b0000001?????, 3'b111, 7'b0111011}: 
         info = '{INSTR_R, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_REM,  1'b1, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // remuw

      // Branches
      {12'b????????????, 3'b000, 7'b1100011}: 
         info = '{INSTR_B, 1'b1, 1'b1, 1'b0, BR_BEQ,  ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // beq
      {12'b????????????, 3'b001, 7'b1100011}: 
         info = '{INSTR_B, 1'b1, 1'b1, 1'b0, BR_BNE,  ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // bne
      {12'b????????????, 3'b100, 7'b1100011}: 
         info = '{INSTR_B, 1'b1, 1'b1, 1'b0, BR_BLT,  ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // blt
      {12'b????????????, 3'b101, 7'b1100011}: 
         info = '{INSTR_B, 1'b1, 1'b1, 1'b0, BR_BGE,  ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // bge
      {12'b????????????, 3'b110, 7'b1100011}: 
         info = '{INSTR_B, 1'b1, 1'b1, 1'b0, BR_BLTU, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // bltu
      {12'b????????????, 3'b111, 7'b1100011}: 
         info = '{INSTR_B, 1'b1, 1'b1, 1'b0, BR_BGEU, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // bgeu

      // Jumps
      {12'b????????????, 3'b???, 7'b1101111}: 
         info = '{INSTR_J, 1'b1, 1'b1, 1'b0, BR_JUMP, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // jal
      {12'b????????????, 3'b000, 7'b1100111}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b0, BR_JUMP, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // jalr

      // LUI, AUIPC
      {12'b????????????, 3'b???, 7'b0110111}: 
         info = '{INSTR_U, 1'b1, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // lui
      {12'b????????????, 3'b???, 7'b0010111}: 
         info = '{INSTR_U, 1'b1, 1'b1, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // auipc

      // CSR
      {12'b????????????, 3'b001, 7'b1110011}: 
         info = '{INSTR_I, 1'b0, 1'b0, 1'b1, BR_NONE, ARITH_SRC1, 1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b1, 1'b0, 1'b0}; // csrrw
      {12'b????????????, 3'b010, 7'b1110011}: 
         info = '{INSTR_I, 1'b0, 1'b0, 1'b1, BR_NONE, ARITH_OR,   1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b1, 1'b0, 1'b0}; // csrrs
      {12'b????????????, 3'b011, 7'b1110011}: 
         info = '{INSTR_I, 1'b0, 1'b0, 1'b1, BR_NONE, ARITH_ANDN, 1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b1, 1'b0, 1'b0}; // csrrc
      {12'b????????????, 3'b101, 7'b1110011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b1, BR_NONE, ARITH_SRC1, 1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b1, 1'b0, 1'b0}; // csrrwi
      {12'b????????????, 3'b110, 7'b1110011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b1, BR_NONE, ARITH_OR,   1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b1, 1'b0, 1'b0}; // csrrsi
      {12'b????????????, 3'b111, 7'b1110011}: 
         info = '{INSTR_I, 1'b1, 1'b0, 1'b1, BR_NONE, ARITH_ANDN, 1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b1, 1'b0, 1'b0}; // csrrci

      // System
      {12'h000, 3'b000, 7'b1110011}: 
         info = '{INSTR_I, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // ecall
      {12'h001, 3'b000, 7'b1110011}: 
         info = '{INSTR_I, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // ebreak
      {12'h102, 3'b000, 7'b1110011}: 
         info = '{INSTR_I, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b1, 1'b0}; // sret
      {12'h302, 3'b000, 7'b1110011}: 
         info = '{INSTR_I, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b1, 1'b0}; // mret
      {12'b0001001?????, 3'b000, 7'b1110011}:
         info = '{INSTR_I, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_ADD,  1'b0, 1'b0, LS_NONE,  MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0}; // sfence.vma

      // Trap / Custom
      {12'b????????????, 3'b???, 7'b1101011}: 
         info = '{INSTR_TRAP, 1'b0, 1'b0, 1'b0, BR_NONE, ARITH_ADD, 1'b0, 1'b0, LS_NONE, MSIZE1, 1'b0, 1'b0, 1'b0, 1'b0};

      default: info = DECODE_DEFAULT;
    endcase
  end

  /* ----------------------------------------------------------------80-- */
  /* 3. Immediate Generation */
  /* ----------------------------------------------------------------80-- */
  word_t imm;
  always_comb begin : imm_gen
    case (info.itype)
      INSTR_I: imm = {{52{in.instr[31]}}, in.instr[31:20]};
      INSTR_S: imm = {{52{in.instr[31]}}, in.instr[31:25], in.instr[11:7]};
      INSTR_B: imm = {{52{in.instr[31]}}, in.instr[7], in.instr[30:25], in.instr[11:8], 1'b0};
      INSTR_U: imm = {{32{in.instr[31]}}, in.instr[31:12], 12'b0};
      INSTR_J: imm = {{44{in.instr[31]}}, in.instr[19:12], in.instr[20], in.instr[30:21], 1'b0};
      default: imm = '0;
    endcase

    /* Override for CSR Immediate (zimm) */
    if (info.use_csr && funct3[2]) begin
      imm = {59'b0, rs1};
    end
  end

  /* ----------------------------------------------------------------80-- */
  /* 4. Exception Helper */
  /* ----------------------------------------------------------------80-- */
  function automatic exc_t illegal_instr_except(u32 instr);
    return '{
      present:  1'b1,
      cause:    64'd2,
      val:      {32'b0, instr}
    };
  endfunction

  /* ----------------------------------------------------------------80-- */
  /* 5. Output Logic */
  /* ----------------------------------------------------------------80-- */
  always_comb begin : output_driver
    out = '0;
    out.trap = (info.itype == INSTR_TRAP);
    out.rs1  = rs1;
    out.rs2  = {7'b0, rs2};
    out.imm  = imm;

    /* EX OP */
    out.ex_op.dr_op.use_imm = info.use_imm;
    out.ex_op.dr_op.use_pc  = info.use_pc;
    out.ex_op.dr_op.use_csr = info.use_csr;
    out.ex_op.br_op         = info.br_op;
    out.ex_op.alu_op.op     = info.alu_op;
    out.ex_op.alu_op.wd     = info.alu_wd;
    out.ex_op.alu_op.sgn    = info.alu_sgn;

    /* LS OP */
    out.ls_op.ls_type = info.ls_type;
    out.ls_op.size    = info.ls_size;
    out.ls_op.sgn     = info.ls_sgn;

    /* WB OP */
    out.wb_op.rd   = rd;
    out.wb_op.wcsr = info.wb_wcsr;
    out.wb_op.csrd = '0;

    /* Exception OP */
    out.exc_op.ret = info.exc_ret;
    out.exc_op.ret_type = (imm12 == 12'h302) ? RET_M : RET_S;

    /* 5a. LUI/AUIPC Overrides */
    if (info.itype == INSTR_U) begin
      if (opcode == 7'b0110111) begin // LUI: Calculate 0 + imm
        out.rs1 = '0;
      end
    end

    /* 5b. Branch/Store Overrides */
    if (info.itype == INSTR_B || info.itype == INSTR_S) begin
      out.wb_op.rd = 5'b0;
    end

    /* 5c. CSR Overrides */
    if (info.use_csr) begin
      out.wb_op.csrd = imm12;
      out.rs2        = imm12; // CSR address
      
      /* RS/RC instructions with rs1 == 0 do not write to CSR */
      if (funct3[1:0] != 2'b01 && rs1 == 5'b0) begin
        out.wb_op.wcsr = 1'b0;
      end

      /* Immediate variants do not read regfile */
      if (funct3[2]) begin
        out.rs1 = '0;
      end
    end

    /* 5d. Exception Handling */
    out.exc = '0;
    if (info.illegal) begin
      out.exc = illegal_instr_except(in.instr);
    end else if (opcode == 7'b1110011 && funct3 == 3'b000) begin
      casez (imm12)
        12'h000: begin // ECALL
          case (priv)
            PRIV_U:  out.exc = '{present: 1'b1, cause: 64'd8,  val: '0};
            PRIV_S:  out.exc = '{present: 1'b1, cause: 64'd9,  val: '0};
            PRIV_M:  out.exc = '{present: 1'b1, cause: 64'd11, val: '0};
            default: out.exc = '{present: 1'b1, cause: 64'd11, val: '0};
          endcase
        end
        12'h001: out.exc = '{present: 1'b1, cause: 64'd3,  val: in.pc}; // EBREAK
        12'h102: begin /* handled via info.exc_ret */ end
        12'h302: begin /* handled via info.exc_ret */ end
        12'b0001001?????: begin /* SFENCE.VMA is a legal no-op for this core. */ end
        default: out.exc = illegal_instr_except(in.instr);
      endcase
    end

    /* 5e. Force NOP on internal exception */
    if (out.exc.present) begin
      out.ex_op.br_op   = BR_NONE;
      out.ls_op.ls_type = LS_NONE;
      out.wb_op.rd      = 5'b0;
      out.wb_op.wcsr    = 1'b0;
      out.exc_op.ret    = 1'b0;
    end
  end

endmodule
`endif
