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
    /* Output */
    output id_out_t out
);

itype_t itype;
u7 opcode;
u3 funct3;
u7 funct7;
word_t imm;
creg_addr_t rs1, rs2, rd;

/* 1. Extract raw bits and identify instruction type */
always_comb begin: helper_info
  opcode = in.instr[6:0];
  rd     = in.instr[11:7];
  funct3 = in.instr[14:12];
  rs1    = in.instr[19:15];
  rs2    = in.instr[24:20];
  funct7 = in.instr[31:25];
  imm    = '0;

  case (opcode)
    7'b0000011, // Loads
    7'b0010011, // Arith I
    7'b0011011, // Arith I (Word)
    7'b1100111, // JALR
    7'b1110011: begin // SYSTEM
      itype = INSTR_I;
      imm = {{52{in.instr[31]}}, in.instr[31:20]};
    end
    7'b0110011, // Arith R
    7'b0111011: begin // Arith R (Word)
      itype = INSTR_R;
    end
    7'b0100011: begin // Stores
      itype = INSTR_S;
      imm = {{52{in.instr[31]}}, in.instr[31:25], in.instr[11:7]};
    end
    7'b0110111, // LUI
    7'b0010111: begin // AUIPC
      itype = INSTR_U;
      imm = {{32{in.instr[31]}}, in.instr[31:12], 12'b0};
    end
    7'b1101111: begin // JAL
      itype = INSTR_J;
      imm = {{44{in.instr[31]}},
              in.instr[19:12],
              in.instr[20],
              in.instr[30:21],
              1'b0};
    end
    7'b1100011: begin // Branches
      itype = INSTR_B;
      imm = {{52{in.instr[31]}},
              in.instr[7],
              in.instr[30:25],
              in.instr[11:8], 1'b0};
    end
    7'b1101011: begin // Trap / Custom
      itype = INSTR_TRAP;
    end
    default: begin
      itype = INSTR_ERR;
    end
  endcase
end

function automatic exc_t illegal_instr_except(u32 instr);
  exc_t e = '{
    present:  1'b1,
    cause:    64'd2,
    val:      {32'b0, instr}
  };
  return e;
endfunction

/* 2. Route the policies into your refactored structs */
always_comb begin : output_driver
  out.exc = '0;
  out.trap = (itype == INSTR_TRAP);
  out.rs1 = rs1;
  out.rs2[4:0] = rs2;
  out.imm = imm;

  /* Default EX OP */
  out.ex_op.dr_op.use_imm = 1'b0;
  out.ex_op.dr_op.use_pc  = 1'b0;
  out.ex_op.dr_op.use_csr = 1'b0;
  out.ex_op.br_op   = BR_NONE;
  out.ex_op.alu_op.op = ARITH_ADD;
  out.ex_op.alu_op.wd = 1'b0;
  out.ex_op.alu_op.sgn = 1'b0;

  /* Default LS OP */
  out.ls_op.ls_type = LS_NONE;
  out.ls_op.size = common::MSIZE1;
  out.ls_op.sgn = 1'b0;

  /* Default WB OP */
  out.wb_op.rd = rd;
  out.wb_op.wcsr = 1'b0;
  out.wb_op.csrd = '0;

  /* Exception OP */
  out.exc_op.ret = 1'b0;

  case (itype)
    INSTR_U: begin 
      out.ex_op.dr_op.use_imm = 1'b1;
      out.ex_op.alu_op.op = ARITH_ADD;
      if (opcode == 7'b0010111) begin // AUIPC: Calculate PC + imm
        out.ex_op.dr_op.use_pc = 1'b1;
      end else begin // LUI: Calculate 0 + imm
        out.rs1 = '0; 
      end
    end

    INSTR_S: begin // Stores: Calculate Address (rs1 + imm), don't write to rd
      out.wb_op.rd = 5'b0;
      out.ex_op.dr_op.use_imm = 1'b1;
      out.ex_op.alu_op.op = ARITH_ADD;
      out.ls_op.ls_type = LS_STORE;

      case (funct3)
        3'b000: out.ls_op.size = common::MSIZE1; // sb
        3'b001: out.ls_op.size = common::MSIZE2; // sh
        3'b010: out.ls_op.size = common::MSIZE4; // sw
        3'b011: out.ls_op.size = common::MSIZE8; // sd
        default: begin
          if (!out.exc.present) out.exc = illegal_instr_except(in.instr);
        end
      endcase
    end

    INSTR_I: begin
      out.ex_op.dr_op.use_imm = 1'b1;

      if (opcode == 7'b1100111) begin // JALR: Target is rs1 + imm
        out.ex_op.alu_op.op = ARITH_ADD;
        out.ex_op.br_op = BR_JUMP;
      end else if (opcode == 7'b0000011) begin // Loads: Address (rs1 + imm)
        out.ex_op.alu_op.op = ARITH_ADD;
        out.ls_op.ls_type = LS_LOAD;

        case (funct3)
          3'b000: begin // lb  
            out.ls_op.size = common::MSIZE1;
            out.ls_op.sgn = 1'b1;
          end
          3'b001: begin // lh  
            out.ls_op.size = common::MSIZE2;
            out.ls_op.sgn = 1'b1;
          end
          3'b010: begin // lw  
            out.ls_op.size = common::MSIZE4;
            out.ls_op.sgn = 1'b1;
          end
          3'b011: begin // ld  
            out.ls_op.size = common::MSIZE8;
            out.ls_op.sgn = 1'b1;
          end
          3'b100: begin // lbu 
            out.ls_op.size = common::MSIZE1;
            out.ls_op.sgn = 1'b0;
          end
          3'b101: begin // lhu 
            out.ls_op.size = common::MSIZE2;
            out.ls_op.sgn = 1'b0;
          end
          3'b110: begin // lwu 
            out.ls_op.size = common::MSIZE4;
            out.ls_op.sgn = 1'b0;
          end
          default: begin
            if (!out.exc.present) out.exc = illegal_instr_except(in.instr);
          end
        endcase
      end else if (opcode == 7'b1110011) begin // SYSTEM Opcode
        if (funct3 == 3'b000) begin
          /* --- PRIVILEGE & EXCEPTION INSTRUCTIONS --- */
          out.wb_op.wcsr = 1'b0;
          out.ex_op.dr_op.use_csr = 1'b0; 

          case (imm[11:0])
            12'h000: begin // ECALL
              if (!out.exc.present) begin
                out.exc.present = 1'b1;
                out.exc.cause   = 64'd11; // Environment call from M-mode
                out.exc.val     = '0;
              end
            end
            12'h302: begin // MRET
              out.exc_op.ret = 1'b1;
            end
            12'h001: begin // EBREAK
              if (!out.exc.present) begin
                out.exc.present = 1'b1;
                out.exc.cause   = 64'd3;  // Breakpoint
                out.exc.val     = in.pc;  // Breakpoints often store the PC in tval
              end
            end
            default: begin // Illegal System Instruction
              if (!out.exc.present) begin
                out.exc.present = 1'b1;
                out.exc.cause   = 64'd2;  // Illegal instruction
                out.exc.val     = {32'b0, in.instr}; // Store offending instruction in mtval
              end
            end
          endcase
        end else begin
          /* --- STANDARD CSR INSTRUCTIONS (CSRRW, CSRRS, etc.) --- */
          out.wb_op.csrd = in.instr[31:20];
          out.rs2 = in.instr[31:20]; // csr address
          out.ex_op.dr_op.use_csr = 1'b1;

          /* Immediate / Register */
          if (funct3[2]) begin // imm
            out.ex_op.dr_op.use_imm = 1'b1;
            out.imm = {59'b0, rs1}; // zero extend
            out.rs1 = '0;           // no reg file read
          end else begin // reg
            out.ex_op.dr_op.use_imm = 1'b0;
          end

          /* If it is an RS or RC instruction, and rs1/zimm is 0,
             DO NOT write to the CSR. */
          out.wb_op.wcsr = (funct3[1:0] == 2'b01) ? 1'b1 : (rs1 != 5'b0);

          case (funct3[1:0])
            2'b01: out.ex_op.alu_op.op = ARITH_SRC1; // RW: Pass data1 through
            2'b10: out.ex_op.alu_op.op = ARITH_OR;   // RS: data2 | data1
            2'b11: out.ex_op.alu_op.op = ARITH_ANDN; // RC: data2 & ~data1
            default: begin
              if (!out.exc.present) out.exc = illegal_instr_except(in.instr);
            end
          endcase
        end
      end else begin // Standard I-Type Arithmetic (addi, etc.)
        out.ex_op.alu_op.wd = (opcode == 7'b0011011); // Set 'word' flag
        out.ex_op.alu_op.sgn = (opcode == 7'b0011011); // Default for ADDIW

        case (funct3)
          3'b000: out.ex_op.alu_op.op = ARITH_ADD;
          3'b001: begin 
            out.ex_op.alu_op.op = ARITH_SL;
            out.ex_op.alu_op.sgn = 1'b0;          // SLLI / SLLIW
          end
          3'b010: begin 
            out.ex_op.alu_op.op = ARITH_LT;
            out.ex_op.alu_op.sgn = 1'b1;          // SLTI (Signed)
          end
          3'b011: begin 
            out.ex_op.alu_op.op = ARITH_LT;
            out.ex_op.alu_op.sgn = 1'b0;          // SLTIU (Unsigned)
          end
          3'b100: out.ex_op.alu_op.op = ARITH_XOR;
          3'b101: begin 
            out.ex_op.alu_op.op = ARITH_SR;
            out.ex_op.alu_op.sgn = in.instr[30];  // SRLI/SRAI / SRLIW/SRAIW
          end
          3'b110: out.ex_op.alu_op.op = ARITH_OR;
          3'b111: out.ex_op.alu_op.op = ARITH_AND;
          default: begin
            if (!out.exc.present) out.exc = illegal_instr_except(in.instr);
          end
        endcase
      end
    end

    INSTR_R: begin
      // R-Type Arithmetic: No immediate, write to rd
      out.ex_op.dr_op.use_imm = 1'b0;
      out.ex_op.alu_op.wd = (opcode == 7'b0111011);

      if (funct7 == 7'b0000001) begin // M-Extension
        case (funct3)
          3'b000: out.ex_op.alu_op.op = ARITH_MUL;
          3'b100: begin // DIV
            out.ex_op.alu_op.op = ARITH_DIV;
            out.ex_op.alu_op.sgn = 1'b1;
          end
          3'b101: begin // DIVU
            out.ex_op.alu_op.op = ARITH_DIV;
            out.ex_op.alu_op.sgn = 1'b0;
          end
          3'b110: begin // REM
            out.ex_op.alu_op.op = ARITH_REM;
            out.ex_op.alu_op.sgn = 1'b1;
          end
          3'b111: begin // REMU
            out.ex_op.alu_op.op = ARITH_REM;
            out.ex_op.alu_op.sgn = 1'b0;
          end
          default: begin
            if (!out.exc.present) out.exc = illegal_instr_except(in.instr);
          end
        endcase
      end else begin // Base Arithmetic
        out.ex_op.alu_op.sgn = (opcode == 7'b0111011); // Default for ADDW/SUBW

        case (funct3)
          3'b000: out.ex_op.alu_op.op = (funct7[5]) ? ARITH_SUB : ARITH_ADD;
          3'b001: begin 
            out.ex_op.alu_op.op = ARITH_SL;
            out.ex_op.alu_op.sgn = 1'b0;          // SLL / SLLW
          end
          3'b010: begin 
            out.ex_op.alu_op.op = ARITH_LT;
            out.ex_op.alu_op.sgn = 1'b1;          // SLT (Signed)
          end
          3'b011: begin 
            out.ex_op.alu_op.op = ARITH_LT;
            out.ex_op.alu_op.sgn = 1'b0;          // SLTU (Unsigned)
          end
          3'b100: out.ex_op.alu_op.op = ARITH_XOR;
          3'b101: begin 
            out.ex_op.alu_op.op = ARITH_SR;
            out.ex_op.alu_op.sgn = funct7[5];     // SRL/SRA / SRLW/SRAW
          end
          3'b110: out.ex_op.alu_op.op = ARITH_OR;
          3'b111: out.ex_op.alu_op.op = ARITH_AND;
          default: begin
            if (!out.exc.present) out.exc = illegal_instr_except(in.instr);
          end
        endcase
      end
    end

    INSTR_J: begin // JAL
      out.ex_op.dr_op.use_imm = 1'b1;
      out.ex_op.dr_op.use_pc  = 1'b1; // Target is PC + imm
      out.ex_op.alu_op.op = ARITH_ADD;
      out.ex_op.br_op = BR_JUMP;
    end

    INSTR_B: begin
      out.wb_op.rd = 5'b0;      // Branches never write to registers!
      out.ex_op.dr_op.use_imm = 1'b1;
      out.ex_op.dr_op.use_pc  = 1'b1; // Target is PC + imm
      out.ex_op.alu_op.op = ARITH_ADD;

      case (funct3)
        3'b000: out.ex_op.br_op = BR_BEQ;
        3'b001: out.ex_op.br_op = BR_BNE;
        3'b100: out.ex_op.br_op = BR_BLT;
        3'b101: out.ex_op.br_op = BR_BGE;
        3'b110: out.ex_op.br_op = BR_BLTU;
        3'b111: out.ex_op.br_op = BR_BGEU;
        default: begin
          if (!out.exc.present) out.exc = illegal_instr_except(in.instr);
        end
      endcase
    end

    INSTR_TRAP: begin
      /* Do nothing. */
    end

    INSTR_ERR: begin
      if (!out.exc.present) out.exc = illegal_instr_except(in.instr);
    end

    default: begin
      if (!out.exc.present) out.exc = illegal_instr_except(in.instr);
    end
  endcase
end
endmodule
`endif