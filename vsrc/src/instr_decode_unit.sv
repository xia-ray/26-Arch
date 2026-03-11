`ifndef __IDU_SV
`define __IDU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

import common::*;

module instr_decode_unit(
  /* Input from IFU */
  input id_req_t req,
  /* Register File Read Bus */
  output rrbus_req_t rbus_req,
  input rrbus_resp_t rbus_res,
  /* Output to EXU */
  output id_res_t res
);

  u7 opcode;
  always_comb begin : decode_logic
    /* 0 initialize outputs. */
    res = '0; 
    rbus_req = '0;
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
    rbus_req.addr1 = res.rs1_addr;
    rbus_req.addr2 = res.rs2_addr;
    res.rs1 = rbus_res.data1;
    res.rs2 = rbus_res.data2;
    /* Instruction decoding. */
    res.word = 1'b0;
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
      /* Unrecongnized */
      default: begin
        res.instr_fmt = INSTR_NONE;
        $fatal(1,
               "IDU Error: Unrecognized opcode %b at PC %x",
               opcode,
               req.pc
        );
      end
    endcase
    /* Immediate */
    case (res.instr_fmt)
      INSTR_I: res.imm = { {52{req.instr[31]}}, req.instr[31:20] };
      INSTR_S: res.imm = { {52{req.instr[31]}},
                           req.instr[31:25],
                           req.instr[11:7] };
      INSTR_B: res.imm = { {52{req.instr[31]}},
                           req.instr[7],
                           req.instr[30:25],
                           req.instr[11:8],
                           1'b0 };
      INSTR_U: res.imm = { {32{req.instr[31]}}, req.instr[31:12], 12'b0 };
      INSTR_J: res.imm = { {44{req.instr[31]}},
                           req.instr[19:12],
                           req.instr[20],
                           req.instr[30:21],
                           1'b0 };
      default: res.imm = 64'b0;
    endcase
    /* Arithmetic operation. */
    res.op1_pc  = 1'b0;
    res.op2_imm = 1'b0;
    res.alu_op  = ALU_NONE;
    case (opcode)
      /* R */
      7'b0110011, 7'b0111011: begin 
        case (res.funct3)
          3'b000: res.alu_op = (res.funct7[5]) ? ALU_SUB : ALU_ADD;
          3'b100: res.alu_op = ALU_XOR;
          3'b110: res.alu_op = ALU_OR;
          3'b111: res.alu_op = ALU_AND;
          /* Add MUL/DIV here later by checking funct7 == 7'b0000001. */
          default: res.alu_op = ALU_NONE;
        endcase
      end
      /* I */
      7'b0010011, 7'b0011011: begin
        res.op2_imm = 1'b1;
        case (res.funct3)
          3'b000: res.alu_op = ALU_ADD;
          3'b100: res.alu_op = ALU_XOR;
          3'b110: res.alu_op = ALU_OR;
          3'b111: res.alu_op = ALU_AND;
          default: res.alu_op = ALU_NONE;
        endcase
      end
      /* L & S */
      7'b0000011, 7'b0100011: begin 
        res.op2_imm = 1'b1; // Address = rs1 + imm
        res.alu_op  = ALU_ADD;
      end
      /* AUIPC (PC + Immediate) */
      7'b0010111: begin
        res.op1_pc  = 1'b1; 
        res.op2_imm = 1'b1;
        res.alu_op  = ALU_ADD;
      end
      /* LUI (0 + Immediate) */
      7'b0110111: begin
        res.op2_imm = 1'b1;
        res.alu_op  = ALU_ADD;
      end
      default: begin end
    endcase
  end

endmodule

`endif
