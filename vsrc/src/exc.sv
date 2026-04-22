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
  input interrupt_sig_t interrupt_in,
  input logic has_interrupt,
  output logic ack_interrupt,
  input instr_state_t wb_state,
  input addr_t wb_pc_out, // used for trap trigger
  /* Priviledge Mode */
  input priv_t priv,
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
word_t trap_cause;
word_t trap_tval;

always_comb begin: top
  trap = 1'b0;
  ret = 1'b0;
  ack_interrupt = 1'b0;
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
  end else if (has_interrupt) begin
    suppress_til_exu = 1'b1;
    if (wb_state.valid & wb_state.suppress) begin
      /* Reached suppressed instruction. */
      trap = 1'b1;
      ack_interrupt = 1'b1;
    end
    $info("Interrupt triggered at %x.", wb_pc_out);
  /* Flush for safety. */
  end else if (ls_eout.present) begin
    suppress_til_lsu = 1'b1;
  end else if (ex_eout.present) begin
    suppress_til_exu = 1'b1;
  end
end

always_comb begin: trap_payload_driver
  trap_cause = '0;
  trap_tval = '0;
  if (wb_eout.present) begin
    trap_cause = wb_eout.cause;
    trap_tval = wb_eout.val;
  end else if (has_interrupt) begin
    trap_cause = interrupt_in.cause;
  end
end

logic delegate;
always_comb begin: delegation_logic
  delegate = 1'b0;
  if (has_interrupt) begin
    delegate = interrupt_in.delegate;
  end else if (wb_eout.present && (priv <= PRIV_S)) begin
    delegate = csr_trap_rbus.medeleg[wb_eout.cause[5:0]];
  end
end

always_comb begin: csr_trap_bus_driver
  csr_trap_wbus = '0;
  if (trap) begin
    csr_trap_wbus = '{
      priv:   delegate ? PRIV_S : PRIV_M,
      pc:     wb_pc_out,
      cause:  trap_cause,
      tval:   trap_tval,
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
    nxt_pc  = (exc_op.ret_type == RET_M) ? csr_trap_rbus.mepc :
                                           csr_trap_rbus.sepc;
    rd_pc   = 1'b1;
  end
end

endmodule

`endif
