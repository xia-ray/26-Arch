`ifndef __CSR_FILE_SV
`define __CSR_FILE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`include "include/csr.sv"
`endif

import common::*;
import core_common::*;
import csr_pkg::*;

module csr_file (
  input logic clk, rst,
  /* Read (Combinational) */
  input csrrbus_req_t rbus_req,
  output csrrbus_resp_t rbus_resp,
  /* Write (Synchronized) */
  input csrwbus_req_t wbus_req
);

localparam word_t SIE_MASK = 64'h222;
localparam word_t SIP_MASK = 64'h222;

/* Registers */
word_t mscratch;
word_t mhartid;
word_t mcycle;
u64 mepc;
word_t mcause;
word_t mtval;
mstatus_t mstatus;
word_t mtvec;
word_t medeleg;
word_t mideleg;
word_t mie;
word_t mip;
satp_t satp;
word_t stvec;
u64 sepc;
word_t scause;
word_t stval;
word_t sscratch;
word_t pmpcfg0;
word_t pmpaddr0;
word_t sstatus;
word_t sie;
word_t sip;

assign sstatus = word_t'(mstatus) & SSTATUS_MASK;
assign sie = mie & SIE_MASK;
assign sip = mip & SIP_MASK;

always_comb begin: rbus_driver
  rbus_resp.data = '0;
  case (rbus_req.addr)
    CSR_MSCRATCH: rbus_resp.data = mscratch;
    CSR_MHARTID:  rbus_resp.data = mhartid;
    CSR_MCYCLE:   rbus_resp.data = mcycle;
    CSR_MEPC:     rbus_resp.data = mepc;
    CSR_MCAUSE:   rbus_resp.data = mcause;
    CSR_MTVAL:    rbus_resp.data = mtval;
    CSR_MSTATUS:  rbus_resp.data = word_t'(mstatus) & MSTATUS_MASK;
    CSR_MTVEC:    rbus_resp.data = mtvec;
    CSR_MEDELEG:  rbus_resp.data = medeleg;
    CSR_MIDELEG:  rbus_resp.data = mideleg;
    CSR_MIE:      rbus_resp.data = mie;
    CSR_MIP:      rbus_resp.data = mip;
    CSR_SATP:     rbus_resp.data = word_t'(satp);
    CSR_STVEC:    rbus_resp.data = stvec;
    CSR_SSTATUS:  rbus_resp.data = sstatus;
    CSR_SSCRATCH: rbus_resp.data = sscratch;
    CSR_SEPC:     rbus_resp.data = sepc;
    CSR_SCAUSE:   rbus_resp.data = scause;
    CSR_STVAL:    rbus_resp.data = stval;
    CSR_SIE:      rbus_resp.data = sie;
    CSR_SIP:      rbus_resp.data = sip;
    CSR_PMPCFG0:  rbus_resp.data = pmpcfg0;
    CSR_PMPADDR0: rbus_resp.data = pmpaddr0;
    default:      ;
  endcase
end

always_ff @(posedge clk) begin: wbus_driver
  /* Reset */
  if (rst) begin
    mhartid       <= 64'b0;
    mcycle        <= 64'b0;
    mscratch      <= 64'b0;
    mepc          <= 64'b0;
    mcause        <= 64'b0;
    mtval         <= 64'b0;
    mstatus       <= '0;
    mtvec         <= 64'b0;
    medeleg       <= 64'b0;
    mideleg       <= 64'b0;
    mie           <= 64'b0;
    mip           <= 64'b0;
    satp          <= '0;
    stvec         <= 64'b0;
    sepc          <= 64'b0;
    scause        <= 64'b0;
    stval         <= 64'b0;
    sscratch      <= 64'b0;
    pmpcfg0       <= 64'b0;
    pmpaddr0      <= 64'b0;
  end else begin
    /* Update mcycle. */
    mcycle <= mcycle + 64'd1;
    /* Write to register. */
    if (wbus_req.en) begin
      case (wbus_req.addr)
        CSR_MSCRATCH: mscratch <= wbus_req.data;
        CSR_MEPC:     mepc <= wbus_req.data;
        CSR_MCAUSE:   mcause <= wbus_req.data;
        CSR_MTVAL:    mtval <= wbus_req.data;
        CSR_MTVEC:    mtvec <= wbus_req.data & MTVEC_MASK;
        CSR_MEDELEG:  medeleg <= wbus_req.data & MEDELEG_MASK;
        CSR_MIDELEG:  mideleg <= wbus_req.data & MIDELEG_MASK;
        CSR_MIE:      mie <= wbus_req.data;
        CSR_MIP:      mip <= wbus_req.data & MIP_MASK;
        CSR_SATP:     satp <= satp_t'(wbus_req.data);
        CSR_MSTATUS:  mstatus <= mstatus_t'(wbus_req.data & MSTATUS_MASK);
        CSR_STVEC:    stvec <= wbus_req.data & MTVEC_MASK;
        CSR_SSTATUS:  mstatus <= mstatus_t'((word_t'(mstatus) & ~SSTATUS_MASK) |
                                            (wbus_req.data & SSTATUS_MASK));
        CSR_SSCRATCH: sscratch <= wbus_req.data;
        CSR_SEPC:     sepc <= wbus_req.data;
        CSR_SCAUSE:   scause <= wbus_req.data;
        CSR_STVAL:    stval <= wbus_req.data;
        CSR_SIE:      mie <= (mie & ~SIE_MASK) | (wbus_req.data & SIE_MASK);
        CSR_SIP:      mip <= ((mip & ~SIP_MASK) | (wbus_req.data & SIP_MASK)) & MIP_MASK;
        CSR_PMPCFG0:  pmpcfg0 <= wbus_req.data;
        CSR_PMPADDR0: pmpaddr0 <= wbus_req.data;
        default:      ;
      endcase
    end
  end
end

endmodule

`endif
