`ifndef __IF_STAGE_SV
`define __IF_STAGE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module if_stage (
  /* PC */
  input addr_t curr_pc,
  output addr_t next_pc,
  /* Pipeline Register */
  output instr_state_t state_out,
  /* Instruction Memory Access */
  output mmu_ireq_t ireq,
  input  mmu_iresp_t iresp,
  /* Redirection */
  input logic rd_signal,
  input addr_t rd_dst_signal,
  output logic ack_rd_signal,
  /* Output */
  output if_out_t out
);

  logic ifu_valid;

  ifu ifu_inst(
    .curr_pc(curr_pc),
    .next_pc(next_pc),
    .ireq(ireq),
    .iresp(iresp),
    .rd_signal(rd_signal),
    .rd_dst_signal(rd_dst_signal),
    .ack_rd_signal(ack_rd_signal),
    .out(out),
    .valid(ifu_valid)
  );

  always_comb begin
    state_out = '{
      valid:    ifu_valid,
      suppress: 1'b0
    };
  end

endmodule

`endif
