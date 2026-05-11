`ifndef __IFU_SV
`define __IFU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module ifu (
  /* PC */
  input addr_t curr_pc,
  output addr_t next_pc,
  /* Instrucion Memory Acess */
  output mmu_ireq_t ireq,
  input  mmu_iresp_t iresp,
  /* Redirection */
  input logic rd_signal,
  input addr_t rd_dst_signal,
  output logic ack_rd_signal,
  /* Output */
  output if_out_t out,
  output logic valid
);

always_comb begin: ibus_driver
  ireq.valid = 1'b1;
  ireq.vaddr = curr_pc;
end

always_comb begin: pc_driver
  ack_rd_signal = 1'b0;
  if (!iresp.done & !iresp.exc.present) // wait for ibus
    next_pc = curr_pc;
  else if (rd_signal) begin
    next_pc = rd_dst_signal;
    ack_rd_signal = 1'b1;
  end else
    next_pc = curr_pc + 4; // sequential execution
end

always_comb begin : output_driver
  out.instr = NOP;
  out.pc = '0;
  out.exc = '0;
  valid = 1'b0;
  /* Discard instruction if branch. */
  if (!rd_signal) begin
    if (iresp.exc.present) begin
      out.pc = curr_pc;
      out.exc = iresp.exc;
      valid = 1'b1;
    end else if (iresp.done) begin
      out.instr = iresp.instr;
      out.pc = curr_pc;
      valid = 1'b1;
    end
  end
end

endmodule

`endif
