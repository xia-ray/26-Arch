`ifndef __INTERRUPT_SIGNAL_SV
`define __INTERRUPT_SIGNAL_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module interrupt_signal(
  input logic clk,
  input logic rst,
  input priv_t priv,
  input csr_trap_rbus_t csr_trap_rbus,
  output interrupt_sig_t dout,
  output logic has_signal,
  input logic ack
);

localparam int MSTATUS_SIE_BIT = 1;
localparam int MSTATUS_MIE_BIT = 3;
localparam u6 IRQ_S_SOFT = 6'd1;
localparam u6 IRQ_M_SOFT = 6'd3;
localparam u6 IRQ_S_TIMER = 6'd5;
localparam u6 IRQ_M_TIMER = 6'd7;
localparam u6 IRQ_S_EXT = 6'd9;
localparam u6 IRQ_M_EXT = 6'd11;

function automatic word_t irq_cause(input u6 code);
  irq_cause = (word_t'(1) << 63) | word_t'(code);
endfunction

interrupt_sig_t din;
logic push;
always_comb begin: interrupt_driver
  word_t pending_m;
  word_t pending_s;

  din = '0;
  push = 1'b0;
  pending_m = csr_trap_rbus.mip & csr_trap_rbus.mie & ~csr_trap_rbus.mideleg;
  pending_s = csr_trap_rbus.mip & csr_trap_rbus.mie & csr_trap_rbus.mideleg;

  if ((priv != PRIV_M) || csr_trap_rbus.mstatus[MSTATUS_MIE_BIT]) begin
    if (pending_m[IRQ_M_EXT]) begin
      din = '{delegate: 1'b0, cause: irq_cause(IRQ_M_EXT)};
      push = 1'b1;
    end else if (pending_m[IRQ_M_SOFT]) begin
      din = '{delegate: 1'b0, cause: irq_cause(IRQ_M_SOFT)};
      push = 1'b1;
    end else if (pending_m[IRQ_M_TIMER]) begin
      din = '{delegate: 1'b0, cause: irq_cause(IRQ_M_TIMER)};
      push = 1'b1;
    end
  end

  if (!push && (priv != PRIV_M) &&
      ((priv == PRIV_U) || csr_trap_rbus.sstatus[MSTATUS_SIE_BIT])) begin
    if (pending_s[IRQ_S_EXT]) begin
      din = '{delegate: 1'b1, cause: irq_cause(IRQ_S_EXT)};
      push = 1'b1;
    end else if (pending_s[IRQ_S_SOFT]) begin
      din = '{delegate: 1'b1, cause: irq_cause(IRQ_S_SOFT)};
      push = 1'b1;
    end else if (pending_s[IRQ_S_TIMER]) begin
      din = '{delegate: 1'b1, cause: irq_cause(IRQ_S_TIMER)};
      push = 1'b1;
    end
  end
end

signal_slot #(interrupt_sig_t, 1'b0, 1'b1) interrupt_slot (
  .clk        (clk),
  .rst        (rst),
  .din        (din),
  .dout       (dout),
  .push       (push),
  .has_signal (has_signal),
  .ack        (ack)
);

endmodule

`endif
