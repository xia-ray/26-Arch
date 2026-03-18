`ifndef __IDU_SV
`define __IDU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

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
    output id_out_t out,
    output logic except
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
      7'b1100111: begin // JALR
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
      7'b0110111: begin // LUI
        itype = INSTR_U;
        imm = {{32{in.instr[31]}}, in.instr[31:12], 12'b0};
      end
      7'b1101011: begin // Trap / Custom
        itype = INSTR_TRAP;
      end
      default: begin
        itype = INSTR_ERR;
      end
    endcase
  end

  /* 2. Route the policies into your refactored structs */
  always_comb begin : output_driver
    except = 1'b0;

    out.pc = in.pc;
    out.instr = in.instr;
    out.trap = (itype == INSTR_TRAP);
    out.rs1 = rs1;
    out.rs2 = rs2;
    out.imm = imm;

    /* Default EX OP */
    out.ex_op.use_imm = 1'b0;
    out.ex_op.alu_op.op = ARITH_ADD;
    out.ex_op.alu_op.wd = 1'b0;
    out.ex_op.alu_op.sgn = 1'b0;
    
    /* Default LS OP */
    out.ls_op.ls_type = LS_NONE;
    out.ls_op.size = common::MSIZE1;
    out.ls_op.sgn = 1'b0;
    
    /* Default WB OP */
    out.wb_op.rd = rd;

    case (itype)
      INSTR_U: begin // LUI: Calculate (0 + imm), write to rd
        out.rs1 = '0; 
        out.ex_op.use_imm = 1'b1;
        out.ex_op.alu_op.op = ARITH_ADD;
      end
      
      INSTR_S: begin // Stores: Calculate Address (rs1 + imm), don't write to rd
        out.wb_op.rd = 5'b0;
        out.ex_op.use_imm = 1'b1;
        out.ex_op.alu_op.op = ARITH_ADD;
        out.ls_op.ls_type = LS_STORE;
        
        case (funct3)
          3'b000: out.ls_op.size = common::MSIZE1; // sb
          3'b001: out.ls_op.size = common::MSIZE2; // sh
          3'b010: out.ls_op.size = common::MSIZE4; // sw
          3'b011: out.ls_op.size = common::MSIZE8; // sd
          default: except = 1'b1;
        endcase
      end

      INSTR_I: begin
        out.ex_op.use_imm = 1'b1;
        
        if (opcode == 7'b0000011) begin // Loads: Address (rs1 + imm),
                                        // read memory, write to rd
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
            default: except = 1'b1;
          endcase
        end else begin // Standard I-Type Arithmetic (addi, etc.)
          out.ex_op.alu_op.wd = (opcode == 7'b0011011); // Set 'word' flag
          out.ex_op.alu_op.sgn = (opcode == 7'b0011011);
          
          case (funct3)
            3'b000: out.ex_op.alu_op.op = ARITH_ADD;
            3'b100: out.ex_op.alu_op.op = ARITH_XOR;
            3'b110: out.ex_op.alu_op.op = ARITH_OR;
            3'b111: out.ex_op.alu_op.op = ARITH_AND;
            default: except = 1'b1; 
          endcase
        end
      end

      INSTR_R: begin
        // R-Type Arithmetic: No immediate, write to rd
        out.ex_op.use_imm = 1'b0;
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
            default: except = 1'b1;
          endcase
        end else begin // Base Arithmetic
          out.ex_op.alu_op.sgn = (opcode == 7'b0111011);
          case (funct3)
            3'b000: out.ex_op.alu_op.op = (funct7[5]) ? ARITH_SUB : ARITH_ADD;
            3'b100: out.ex_op.alu_op.op = ARITH_XOR;
            3'b110: out.ex_op.alu_op.op = ARITH_OR;
            3'b111: out.ex_op.alu_op.op = ARITH_AND;
            // Note: Add Shifts and SLT here!
            default: except = 1'b1;
          endcase
        end
      end
      INSTR_B: begin
        except = 1'b1;
        out = IDDEFAULT;
        $fatal(1, "Branch instruction not supported.");
      end
      
      INSTR_TRAP: begin
        /* Do nothing. */
      end

      INSTR_ERR: begin
        except = 1'b1;
        out = IDDEFAULT;
      end
      default: begin
        except = 1'b1;
        out = IDDEFAULT;
        $fatal(1, "Invalid instruction format: %b.", itype);
      end
    endcase
  end
endmodule
`endif