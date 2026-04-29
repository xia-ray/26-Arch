`ifndef __CSR_FILE_SV
`define __CSR_FILE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`include "include/csr.sv"
`endif

import common::*;
import core_pkg::*;
import csr_pkg::*;

module csr_file (
  input logic clk, rst,
  /* Priviledge Mode */
  output priv_t priv,
  /* Interruption Input */
  input csr_in_t csr_in,
  /* Read (Combinational) */
  input csr_rbus_req_t rbus_req,
  output csr_rbus_resp_t rbus_resp,
  /* Write (Synchronized) */
  input csr_wbus_req_t wbus_req,
  /* Trap Bus */
  output csr_trap_rbus_t trap_rbus,
  input csr_trap_wbus_t trap_wbus,
  /* MMU Bus */
  output csr_mmu_rbus_t mmu_rbus,
  /* Ret Bus */
  input exc_op_t exc_op
);

localparam word_t SIE_MASK = 64'h222;
localparam word_t SIP_MASK = 64'h222;

/* Registers */
word_t mscratch;
word_t mhartid;
word_t mcycle;
word_t mepc;
word_t mcause;
word_t mtval;
mstatus_t mstatus;
word_t sstatus;
assign sstatus = word_t'(mstatus) & SSTATUS_MASK;
word_t mtvec;
word_t mie;
word_t mip;
word_t mip_sw;
assign mip = (mip_sw & MIP_MASK)
           | (word_t'(csr_in.swint) << 3)
           | (word_t'(csr_in.trint) << 7)
           | (word_t'(csr_in.exint) << 11);
word_t sie;
assign sie = mie & SIE_MASK;
word_t sip;
assign sip = mip & SIP_MASK;
satp_t satp;
word_t medeleg;
word_t mideleg;
word_t stvec;
word_t sepc;
word_t scause;
word_t stval;
word_t sscratch;
word_t pmpcfg0;
word_t pmpaddr0;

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
    CSR_MIE:      rbus_resp.data = mie;
    CSR_MIP:      rbus_resp.data = mip;
    CSR_SATP:     rbus_resp.data = word_t'(satp);
    CSR_MEDELEG:  rbus_resp.data = medeleg;
    CSR_MIDELEG:  rbus_resp.data = mideleg;
    CSR_STVEC:    rbus_resp.data = stvec;
    CSR_SEPC:     rbus_resp.data = sepc;
    CSR_SCAUSE:   rbus_resp.data = scause;
    CSR_STVAL:    rbus_resp.data = stval;
    CSR_SSCRATCH: rbus_resp.data = sscratch;
    CSR_SSTATUS:  rbus_resp.data = sstatus;
    CSR_SIE:      rbus_resp.data = sie;
    CSR_SIP:      rbus_resp.data = sip;
    CSR_PMPCFG0:  rbus_resp.data = pmpcfg0;
    CSR_PMPADDR0: rbus_resp.data = pmpaddr0;
    default:      rbus_resp.data = '0;
  endcase
end

always_comb begin: trap_rbus_driver
  trap_rbus.mtvec = mtvec;
  trap_rbus.mepc = mepc;
  trap_rbus.mstatus = word_t'(mstatus);
  trap_rbus.mie = mie;
  trap_rbus.mip = mip;
  trap_rbus.stvec = stvec;
  trap_rbus.sepc = sepc;
  trap_rbus.sstatus = sstatus;
  trap_rbus.sie = sie;
  trap_rbus.sip = sip;
  trap_rbus.medeleg = medeleg;
  trap_rbus.mideleg = mideleg;
end

always_comb begin: mmu_rbus_driver
  mmu_rbus.priv = priv;
  mmu_rbus.satp = satp;
  mmu_rbus.mstatus = mstatus;
end

always_ff @(posedge clk) begin: wbus_driver
  /* Reset */
  if (rst) begin
    priv          <= PRIV_M;
    mhartid       <= 64'b0;
    mcycle        <= 64'b0;
    mscratch      <= 64'b0;
    mepc          <= 64'b0;
    mcause        <= 64'b0;
    mtval         <= 64'b0;
    mstatus       <= '0;
    mtvec         <= 64'b0;
    mie           <= 64'b0;
    mip_sw        <= 64'b0;
    satp          <= '0;
    medeleg       <= 64'b0;
    mideleg       <= 64'b0;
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
    /* Trap write (higher priority). */
    if (trap_wbus.wen) begin
      if (trap_wbus.priv == PRIV_M) begin
        mepc <= trap_wbus.pc;
        mcause <= trap_wbus.cause;
        mtval <= trap_wbus.tval;
        mstatus.mpie <= mstatus.mie;
        mstatus.mie  <= 1'b0;
        mstatus.mpp  <= priv;
        priv <= PRIV_M;
      end else begin
        sepc <= trap_wbus.pc;
        scause <= trap_wbus.cause;
        stval <= trap_wbus.tval;
        mstatus.spie <= mstatus.sie;
        mstatus.sie  <= 1'b0;
        mstatus.spp  <= priv[0];
        priv <= PRIV_S;
      end
    /* RET */
    end else if (exc_op.ret) begin
      if (exc_op.ret_type == RET_M) begin
        mstatus.mie  <= mstatus.mpie;
        mstatus.mpie <= 1'b1;
        priv         <= mstatus.mpp;
        mstatus.mpp  <= PRIV_U;
      end else begin
        mstatus.sie  <= mstatus.spie;
        mstatus.spie <= 1'b1;
        priv         <= {1'b0, mstatus.spp};
        mstatus.spp  <= PRIV_U[0];
      end

    /* Software write. */
    end else if (wbus_req.en) begin
      case (wbus_req.addr)
        CSR_MSCRATCH: mscratch <= wbus_req.data;
        CSR_MEPC:     mepc <= wbus_req.data;
        CSR_MCAUSE:   mcause <= wbus_req.data;
        CSR_MTVAL:    mtval <= wbus_req.data;
        CSR_MTVEC:    mtvec <= wbus_req.data & csr_pkg::MTVEC_MASK;
        CSR_MIE:      mie <= wbus_req.data;
        CSR_MIP:      mip_sw <= wbus_req.data & MIP_MASK;
        CSR_SATP: begin
          // satp.MODE is WARL for this core: accept Bare and Sv39 only.
          if (wbus_req.data[63:60] == SATP_MODE_BARE ||
              wbus_req.data[63:60] == SATP_MODE_SV39) begin
            satp <= satp_t'(wbus_req.data);
          end
        end
        CSR_MEDELEG:  medeleg <= wbus_req.data & csr_pkg::MEDELEG_MASK;
        CSR_MIDELEG:  mideleg <= wbus_req.data & csr_pkg::MIDELEG_MASK;
        CSR_STVEC:    stvec <= wbus_req.data & csr_pkg::MTVEC_MASK;
        CSR_SEPC:     sepc <= wbus_req.data;
        CSR_SCAUSE:   scause <= wbus_req.data;
        CSR_STVAL:    stval <= wbus_req.data;
        CSR_SSCRATCH: sscratch <= wbus_req.data;
        CSR_MSTATUS:  mstatus <= mstatus_t'(wbus_req.data & MSTATUS_MASK);
        CSR_SSTATUS:  mstatus <= mstatus_t'((word_t'(mstatus) & ~SSTATUS_MASK) |
                                            (wbus_req.data & SSTATUS_MASK));
        CSR_SIE:      mie <= (mie & ~SIE_MASK) | (wbus_req.data & SIE_MASK);
        CSR_SIP:      mip_sw <= ((mip_sw & ~SIP_MASK) | (wbus_req.data & SIP_MASK)) & MIP_MASK;
        CSR_PMPCFG0:  pmpcfg0 <= wbus_req.data;
        CSR_PMPADDR0: pmpaddr0 <= wbus_req.data;
        default: ; 
      endcase
    end
  end
end

endmodule

`endif
