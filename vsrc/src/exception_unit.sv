`ifndef __EXCEPTION_UNIT_SV
`define __EXCEPTION_UNIT_SV

`ifdef verilator
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module exception_unit(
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

always_comb begin: flush_driver
  flush_til_exu = ex_eout.present;
  flush_til_lsu = ls_eout.present;
  flush_til_wbu = wb_eout.present;
end

always_comb begin: trap_driver
  csr_trap_wbus = '{
    pc:     wb_pc_out,
    cause:  wb_eout.cause,
    tval:   wb_eout.val,
    wen:    wb_eout.present
  };
  nxt_pc  = csr_trap_rbus.mtvec;
  rd_pc   = wb_eout.present;
  if (wb_eout.present) $info("Trap triggered at %x.", wb_pc_out);
end

endmodule

`endif