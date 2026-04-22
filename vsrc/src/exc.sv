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
logic interrupt;
logic interrupt_req;
logic interrupt_delegate;
word_t interrupt_cause;
word_t trap_cause;
word_t trap_tval;

localparam int MSTATUS_SIE_BIT = 1;
localparam int MSTATUS_MIE_BIT = 3;
localparam u6 IRQ_S_SOFT = 6'd1;
localparam u6 IRQ_M_SOFT = 6'd3;
localparam u6 IRQ_S_TIMER = 6'd5;
localparam u6 IRQ_M_TIMER = 6'd7;
localparam u6 IRQ_S_EXT = 6'd9;
localparam u6 IRQ_M_EXT = 6'd11;

always_comb begin: top
  word_t pending_m;
  word_t pending_s;

  trap = 1'b0;
  ret = 1'b0;
  interrupt_req = 1'b0;
  suppress_til_exu = 1'b0;
  suppress_til_lsu = 1'b0;
  suppress_til_wbu = 1'b0;

  pending_m = csr_trap_rbus.mip & csr_trap_rbus.mie & ~csr_trap_rbus.mideleg;
  pending_s = csr_trap_rbus.mip & csr_trap_rbus.mie & csr_trap_rbus.mideleg;

  if ((((priv != PRIV_M) || csr_trap_rbus.mstatus[MSTATUS_MIE_BIT]) &&
       (pending_m[IRQ_M_EXT] || pending_m[IRQ_M_SOFT] || pending_m[IRQ_M_TIMER])) ||
      ((priv != PRIV_M) &&
       ((priv == PRIV_U) || csr_trap_rbus.sstatus[MSTATUS_SIE_BIT]) &&
       (pending_s[IRQ_S_EXT] || pending_s[IRQ_S_SOFT] || pending_s[IRQ_S_TIMER]))) begin
    interrupt_req = 1'b1;
  end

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
  end else if (interrupt_req) begin
    suppress_til_wbu = 1'b1;
    trap = 1'b1;
    $info("Interrupt triggered at %x.", wb_pc_out);
  /* Flush for safety. */
  end else if (ls_eout.present) begin
    suppress_til_lsu = 1'b1;
  end else if (ex_eout.present) begin
    suppress_til_exu = 1'b1;
  end
end

function automatic word_t irq_cause(input u6 code);
  irq_cause = (word_t'(1) << 63) | word_t'(code);
endfunction

always_comb begin
  interrupt = interrupt_req;
end

always_comb begin: trap_payload_driver
  trap_cause = '0;
  trap_tval = '0;
  if (wb_eout.present) begin
    trap_cause = wb_eout.cause;
    trap_tval = wb_eout.val;
  end else if (interrupt) begin
    trap_cause = interrupt_cause;
  end
end

always_comb begin: interrupt_logic
  word_t pending_m;
  word_t pending_s;

  interrupt_delegate = 1'b0;
  interrupt_cause = '0;

  pending_m = csr_trap_rbus.mip & csr_trap_rbus.mie & ~csr_trap_rbus.mideleg;
  pending_s = csr_trap_rbus.mip & csr_trap_rbus.mie & csr_trap_rbus.mideleg;

  if (interrupt && ((priv != PRIV_M) || csr_trap_rbus.mstatus[MSTATUS_MIE_BIT])) begin
    if (pending_m[IRQ_M_EXT]) begin
      interrupt_cause = irq_cause(IRQ_M_EXT);
    end else if (pending_m[IRQ_M_SOFT]) begin
      interrupt_cause = irq_cause(IRQ_M_SOFT);
    end else if (pending_m[IRQ_M_TIMER]) begin
      interrupt_cause = irq_cause(IRQ_M_TIMER);
    end
  end

  if (interrupt_cause == '0 && interrupt && (priv != PRIV_M) &&
      ((priv == PRIV_U) || csr_trap_rbus.sstatus[MSTATUS_SIE_BIT])) begin
    if (pending_s[IRQ_S_EXT]) begin
      interrupt_delegate = 1'b1;
      interrupt_cause = irq_cause(IRQ_S_EXT);
    end else if (pending_s[IRQ_S_SOFT]) begin
      interrupt_delegate = 1'b1;
      interrupt_cause = irq_cause(IRQ_S_SOFT);
    end else if (pending_s[IRQ_S_TIMER]) begin
      interrupt_delegate = 1'b1;
      interrupt_cause = irq_cause(IRQ_S_TIMER);
    end
  end
end

logic delegate;
always_comb begin: delegation_logic
  delegate = 1'b0;
  if (interrupt) begin
    delegate = interrupt_delegate;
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
    nxt_pc  = (exc_op.ret_type == RET_M) ? csr_trap_rbus.mepc : csr_trap_rbus.sepc;
    rd_pc   = 1'b1;
  end
end

endmodule

`endif
