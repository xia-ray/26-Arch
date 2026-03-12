`ifndef __IDU_SV
`define __IDU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

import common::*;

module instr_decode_unit (
    /* Input */
    input id_req_t req,
    /* Register File Read Bus */
    output rrbus_req_t rbus_req,
    input rrbus_resp_t rbus_res,
    /* Output */
    output id_res_t res,
    logic except
);

  always_comb begin: rbus_driver
    assign rbus_req.addr1 = req.instr[19:15];
    assign rbus_req.addr2 = req.instr[24:20];
  end

  u7 opcode;
  always_comb begin : decode_logic
    res = ID_BUBBLE;
    /* Slicing for output. */
    opcode       = req.instr[6:0];
    res.rd_addr  = req.instr[11:7];
    res.funct3   = req.instr[14:12];
    res.rs1_addr = req.instr[19:15];
    res.rs2_addr = req.instr[24:20];
    res.funct7   = req.instr[31:25];
    /* MetaData */
    res.pc       = req.pc;
    res.instr    = req.instr;
    /* Drive register read bus. */
    res.rs1      = rbus_res.data1;
    res.rs2      = rbus_res.data2;
    /* Instruction decoding. */
    case (opcode)
      /* R */
      7'b0110011: res.instr_fmt = INSTR_R;
      /* R (Word) */
      7'b0111011: begin
        res.instr_fmt = INSTR_R;
        res.word = 1'b1;
      end
      /* I */
      7'b0010011, 7'b0000011, 7'b1100111: res.instr_fmt = INSTR_I;
      /* I (Word) */
      7'b0011011: begin
        res.instr_fmt = INSTR_I;
        res.word = 1'b1;
      end
      /* S */
      7'b0100011: res.instr_fmt = INSTR_S;
      /* B */
      7'b1100011: res.instr_fmt = INSTR_B;
      /* U */
      7'b0110111, 7'b0010111: res.instr_fmt = INSTR_U;
      /* J */
      7'b1101111: res.instr_fmt = INSTR_J;
      /* Trap */
      7'b1101011: res.instr_fmt = INSTR_TRAP;
      /* Unrecongnized */
      default: begin
        except = 1'b1;
        $error("IDU Error: Unrecognized opcode %b at PC %x", opcode, req.pc);
      end
    endcase
    /* Immediate */
    case (res.instr_fmt)
      INSTR_I: res.imm = {{52{req.instr[31]}}, req.instr[31:20]};
      INSTR_S: res.imm = {{52{req.instr[31]}}, req.instr[31:25], req.instr[11:7]};
      INSTR_B:
      res.imm = {{52{req.instr[31]}}, req.instr[7], req.instr[30:25], req.instr[11:8], 1'b0};
      INSTR_U: res.imm = {{32{req.instr[31]}}, req.instr[31:12], 12'b0};
      INSTR_J:
      res.imm = {{44{req.instr[31]}}, req.instr[19:12], req.instr[20], req.instr[30:21], 1'b0};
      default: res.imm = 64'b0;
    endcase
    /* Arithmetic operation. */
    case (res.instr_fmt)
      INSTR_R: begin
        case (res.funct3)
          3'b000:  res.alu_op = (res.funct7[5]) ? ALU_SUB : ALU_ADD;
          3'b100:  res.alu_op = ALU_XOR;
          3'b110:  res.alu_op = ALU_OR;
          3'b111:  res.alu_op = ALU_AND;
          /* Add MUL/DIV here later by checking funct7 == 7'b0000001. */
          default: res.alu_op = ALU_ADD;
        endcase
      end
      INSTR_I: begin
        res.op2_imm = 1'b1;
        case (res.funct3)
          3'b000:  res.alu_op = ALU_ADD;
          3'b100:  res.alu_op = ALU_XOR;
          3'b110:  res.alu_op = ALU_OR;
          3'b111:  res.alu_op = ALU_AND;
          default: res.alu_op = ALU_ADD;
        endcase
      end
      INSTR_S: begin
        $error("IDU Error: Store instructions are not supported.");
        except = 1'b1;
      end
      INSTR_B: begin
        $error("IDU Error: Branch instructions are not supported.");
        except = 1'b1;
      end
      INSTR_U: begin
        $error("IDU Error: Upper immediate instructions are not supported.");
        except = 1'b1;
      end
      INSTR_J: begin
        $error("IDU Error: Jump instructions are not supported.");
        except = 1'b1;
      end
      default: begin
        $error("IDU Error: Unrecongnized instruction format: %b", opcode);
        except = 1'b1;
      end
    endcase
  end

endmodule

`endif
