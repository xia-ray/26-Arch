`ifndef __EXCEPTION_UNIT_SV
`define __EXCEPTION_UNIT_SV

`ifdef verilator
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

/**
 * The exception unit is responsible for executing exception returns
 * (MRET, SRET) & triggering traps.
 */
module exception_unit(
  /* Exception Operation */
  input exc_op_t exc_op,
  /* Monitor Pipeline Register Exceptions */
  input exc_t ex_eout, ls_eout, wb_eout,
  input addr_t wb_pc_out, // used for trap trigger
  /* Priviledge Mode */
  priv_t priv,
  /* CSR Trap Bus */
  input csr_trap_rbus_t csr_trap_rbus,
  output csr_trap_wbus_t csr_trap_wbus,
  /* Suppress Signal */
  output logic suppress_til_exu, suppress_til_lsu, suppress_til_wbu,
  /* PC Redirection */
  output addr_t nxt_pc,
  output logic rd_pc
);

logic trap;
logic ret;
always_comb begin: top
  trap = 1'b0;
  ret = 1'b0;
  suppress_til_exu = 1'b0;
  suppress_til_lsu = 1'b0;
  suppress_til_wbu = 1'b0;
  /* Trap */
  if (wb_eout.present) begin
    suppress_til_wbu = 1'b1;
    trap = 1'b1;
    $info("Trap triggered at %x.", wb_pc_out);
  /* Handle RET */
  end else if (exc_op.ret) begin
    suppress_til_wbu = 1'b1;
    ret = 1'b1;
    /* mstatus write is handled by the csr file. */
  /* Flush for safety. */
  end else if (ls_eout.present) begin
    suppress_til_lsu = 1'b1;
  end else if (ex_eout.present) begin
    suppress_til_exu = 1'b1;
  end
end

logic delegate;
always_comb begin: delegation_logic
  delegate = 1'b0;
  if (priv <= PRIV_S) begin
    if (wb_eout.cause[63]) begin // Interrupt
      delegate = csr_trap_rbus.mideleg[wb_eout.cause[5:0]];
    end else begin // Exception
      delegate = csr_trap_rbus.medeleg[wb_eout.cause[5:0]];
    end
  end
end

always_comb begin: csr_trap_bus_driver
  csr_trap_wbus = '0;
  if (trap) begin
    csr_trap_wbus = '{
      priv:   delegate ? PRIV_S : PRIV_M,
      pc:     wb_pc_out,
      cause:  wb_eout.cause,
      tval:   wb_eout.val,
      wen:    1'b1
    };
  end
end

always_comb begin: redirection_driver
  nxt_pc  = '0;
  rd_pc   = 1'b0;
  if (trap) begin
    nxt_pc  = delegate ? csr_trap_rbus.stvec : csr_trap_rbus.mtvec;
    rd_pc   = 1'b1;
  end else if (ret) begin
    nxt_pc  = (exc_op.ret_type == RET_M) ? csr_trap_rbus.mepc : csr_trap_rbus.sepc;
    rd_pc   = 1'b1;
  end
end

endmodule

`endif
