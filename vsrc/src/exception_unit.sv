`ifndef __EXCEPTION_UNIT_SV
`define __EXCEPTION_UNIT_SV

`ifdef verilator
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module exception_unit(
  /* Exception Operation */
  input exc_op_t exc_op,
  /* Monitor Pipeline Register Exceptions */
  input except_t ex_eout, ls_eout, wb_eout,
  input addr_t wb_pc_out,
  /* CSR Trap Bus */
  input csr_trap_rbus_t csr_trap_rbus,
  output csr_trap_wbus_t csr_trap_wbus,
  /* Flush Signal */
  output logic flush_til_exu, flush_til_lsu, flush_til_wbu,
  /* PC Redirection */
  output addr_t nxt_pc,
  output logic rd_pc
);

always_comb begin
  csr_trap_wbus = '0;
  flush_til_exu = '0;
  flush_til_lsu = '0;
  flush_til_wbu = '0;
  nxt_pc = '0;
  rd_pc = '0;
  /* Process wb_eout. */
  if (wb_eout.present) begin
    flush_til_wbu = 1'b1;
    csr_trap_wbus = '{
      pc:     wb_pc_out,
      cause:  wb_eout.cause,
      tval:   wb_eout.val,
      wen:    1'b1
    };
    nxt_pc  = csr_trap_rbus.mtvec;
    rd_pc   = 1'b1;
    $info("Trap triggered at %x.", wb_pc_out);
  end else if (exc_op.ret) begin
    flush_til_wbu = 1'b1;
    nxt_pc = csr_trap_rbus.mepc;
    rd_pc = 1'b1;
    /* mstatus write is handled by the csr file. */
  end else if (ls_eout.present) begin
    flush_til_lsu = 1'b1;
  end else if (ex_eout.present) begin
    flush_til_exu = 1'b1;
  end
end

endmodule

`endif