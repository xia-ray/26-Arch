`ifndef __IDU_SV
`define __IDU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

/**
 * Instruction format: S, B, R, I, U, J.
 *
 * The word instructions are indicated by a seperate flag.
 */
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
    logic except
);

  itype_t itype;
  u7 opcode;
  u3 funct3;
  u7 funct7;
  word_t imm;
  creg_addr_t rs1, rs2, rd;
  always_comb begin: helper_info
    opcode = in.instr[6:0];
    rd     = in.instr[11:7];
    funct3 = in.instr[14:12];
    rs1    = in.instr[19:15];
    rs2    = in.instr[24:20];
    funct7 = in.instr[31:25];
    imm = '0;
    case (opcode)
      /* I Type */
      7'b0000011,
      7'b0010011,
      7'b0011011,
      7'b1100111: begin
        itype = INSTR_I;
        imm = {{52{in.instr[31]}}, in.instr[31:20]};
      end
      /* R Type */
      7'b0110011,
      7'b0111011: begin
        itype = INSTR_R;
      end
      /* Trap */
      7'b1101011: begin
        itype = INSTR_TRAP;
        $info("Trap instruction decoded.");
      end
      default: begin
        itype = INSTR_ERR;
        $warning("Unrecongnized opcode: %b at pc: %x, instr: %x",
                 opcode,
                 in.pc,
                 in.instr);
      end
    endcase
  end

  always_comb begin : output_driver
    out = IDDEFAULT;
    out.imm = imm;
    out.pc = in.pc;
    out.instr = in.instr;
    out.rd = rd;
    out.trap = itype == INSTR_TRAP;
    except = 1'b0;
    case (itype)
      INSTR_I: begin
        out.rs1 = rs1;
        out.rs2 = '0;
        case (opcode)
          7'b0010011,
          7'b0011011: begin
            out.wreg = 1'b1; 
            out.wen = 1'b1;
            out.word_op = (opcode == 7'b0011011) || (opcode == 7'b0111011);
            case (funct3)
              3'b000: out.alu_op = ALU_ADD;
              3'b100: out.alu_op = ALU_XOR;
              3'b110: out.alu_op = ALU_OR;
              3'b111: out.alu_op = ALU_AND;
              default: begin
                out = IDDEFAULT;
                except = 1'b1;
                $warning("Unrecongnized funct3: %b at pc: %x, instr: %x",
                         funct3,
                         in.pc,
                         in.instr);
              end
            endcase
          end
          default: begin
            out = IDDEFAULT;
            except = 1'b1;
            $warning("Unrecongnized funct3: %b at pc: %x, instr: %x",
                     funct3,
                     in.pc,
                     in.instr);
          end
        endcase
      end
      INSTR_R: begin
        out.word_op = (opcode == 7'b0111011); 
        out.rs1 = rs1;
        out.rs2 = rs2;
        out.wreg = 1'b1; 
        out.wen = 1'b1;
        
        if (funct7 == 7'b0000001) begin
          case (funct3)
            3'b000: out.alu_op = ALU_MUL;
            3'b100: out.alu_op = ALU_DIV;
            3'b101: out.alu_op = ALU_DIVU;
            3'b110: out.alu_op = ALU_REM;
            3'b111: out.alu_op = ALU_REMU;
            default: begin
              out = IDDEFAULT;
              except = 1'b1;
              $warning("Unrecognized M-extension funct3: %b at pc: %x",
                       funct3,
                       in.pc);
            end
          endcase
        end else begin
          /* Standard Base Integer Instructions */
          case (funct3)
            3'b000: out.alu_op = (funct7[5]) ? ALU_SUB : ALU_ADD;
            3'b100: out.alu_op = ALU_XOR;
            3'b110: out.alu_op = ALU_OR;
            3'b111: out.alu_op = ALU_AND;
            default: begin
              out = IDDEFAULT;
              except = 1'b1;
              $warning("Unrecognized Base funct3: %b at pc: %x", funct3, in.pc);
            end
          endcase
        end
      end
      INSTR_TRAP: begin
        out = IDDEFAULT;
        out.trap = 1'b1;
      end
      default: begin
        out = IDDEFAULT;
        except = 1'b1;
        $warning("Unrecongnized funct3: %b at pc: %x", funct3, in.pc);
      end
    endcase
  end

endmodule

`endif
