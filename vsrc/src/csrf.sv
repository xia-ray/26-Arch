`ifndef __CSR_FILE_SV
`define __CSR_FILE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

typedef enum csr_addr_t {
  CSR_MSCRATCH  = 12'h340, // R & W
  CSR_MHARTID   = 12'hF14, // R
  CSR_MCYCLE    = 12'hB00, // R (from outside) & increment every cycle
  CSR_MEPC      = 12'h341, // R & mepc[1:0] = '0
  CSR_MCAUSE    = 12'h342, // R & W
  CSR_MTVAL     = 12'h343, // R & W
  CSR_MSTATUS   = 12'h300, // R & W & only implement bits 3, 7, 12:11
  CSR_MTVEC     = 12'h305, // R & W & mtvec[0] -> direct / vectored
  CSR_MIE       = 12'h304, // R & W
  CSR_MIP       = 12'h344, // R & W?
  CSR_SATP      = 12'h180, // R & W & satp[63:60] for MMU mode
  CSR_MEDELEG   = 12'h302, // 
  CSR_MIDELEG   = 12'h303, // 
  CSR_STVEC     = 12'h105,
  CSR_SEPC      = 12'h141,
  CSR_SCAUSE    = 12'h142,
  CSR_STVAL     = 12'h143,
  CSR_SSCRATCH  = 12'h140,
  CSR_SSTATUS   = 12'h100,
  CSR_SIE       = 12'h104,
  CSR_SIP       = 12'h144
} csr_reg_t;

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
  /* Ret Bus */
  input exc_op_t exc_op
);

/* Registers */
word_t mscratch;
word_t mhartid;
word_t mcycle;
logic[62:0] mepc; // [0] = 0
word_t mcause;
word_t mtval;
logic mstatus_mie, mstatus_mpie;
u2 mstatus_mpp;
logic mstatus_sie, mstatus_spie, mstatus_spp;
word_t mstatus;
assign mstatus = {51'b0, mstatus_mpp, 2'b0, mstatus_spp, mstatus_mpie, 1'b0, mstatus_spie,
                  1'b0, mstatus_mie, 1'b0, mstatus_sie, 1'b0};
word_t sstatus;
assign sstatus = {55'b0, mstatus_spp, 2'b0, mstatus_spie, 3'b0, mstatus_sie, 1'b0};
word_t mtvec;
word_t mie;
word_t mip;
logic mip_ssip, mip_stip, mip_seip;
logic mip_msip, mip_mtip, mip_meip;
assign mip_mtip = csr_in.trint;
assign mip_msip = csr_in.swint;
assign mip_meip = csr_in.exint;
assign mip = {52'b0, mip_meip, 1'b0, mip_seip, 1'b0,
                     mip_mtip, 1'b0, mip_stip, 1'b0,
                     mip_msip, 1'b0, mip_ssip, 1'b0};
word_t sie;
assign sie = {54'b0, mie[9], 3'b0, mie[5], 3'b0, mie[1], 1'b0};
word_t sip;
assign sip = {54'b0, mip[9], 3'b0, mip[5], 3'b0, mip[1], 1'b0};
word_t satp;
word_t medeleg;
word_t mideleg;
word_t stvec;
logic[62:0] sepc;
word_t scause;
word_t stval;
word_t sscratch;

always_comb begin: rbus_driver
  case (rbus_req.addr)
    CSR_MSCRATCH: rbus_resp.data = mscratch;
    CSR_MHARTID:  rbus_resp.data = mhartid;
    CSR_MCYCLE:   rbus_resp.data = mcycle;
    CSR_MEPC:     rbus_resp.data = {mepc, 1'b0};
    CSR_MCAUSE:   rbus_resp.data = mcause;
    CSR_MTVAL:    rbus_resp.data = mtval;
    CSR_MSTATUS:  rbus_resp.data = mstatus;
    CSR_MTVEC:    rbus_resp.data = mtvec;
    CSR_MIE:      rbus_resp.data = mie;
    CSR_MIP:      rbus_resp.data = mip;
    CSR_SATP:     rbus_resp.data = satp;
    CSR_MEDELEG:  rbus_resp.data = medeleg;
    CSR_MIDELEG:  rbus_resp.data = mideleg;
    CSR_STVEC:    rbus_resp.data = stvec;
    CSR_SEPC:     rbus_resp.data = {sepc, 1'b0};
    CSR_SCAUSE:   rbus_resp.data = scause;
    CSR_STVAL:    rbus_resp.data = stval;
    CSR_SSCRATCH: rbus_resp.data = sscratch;
    CSR_SSTATUS:  rbus_resp.data = sstatus;
    CSR_SIE:      rbus_resp.data = sie;
    CSR_SIP:      rbus_resp.data = sip;
    default:      rbus_resp.data = '0;
  endcase
end

always_comb begin: trap_rbus_driver
  trap_rbus.mtvec = mtvec;
  trap_rbus.mepc = {mepc, 1'b0};
  trap_rbus.mstatus = mstatus;
  trap_rbus.mie = mie;
  trap_rbus.mip = mip;
  trap_rbus.stvec = stvec;
  trap_rbus.sepc = {sepc, 1'b0};
  trap_rbus.sstatus = sstatus;
  trap_rbus.sie = sie;
  trap_rbus.sip = sip;
  trap_rbus.medeleg = medeleg;
  trap_rbus.mideleg = mideleg;
end

always_ff @(posedge clk) begin: wbus_driver
  /* Reset */
  if (rst) begin
    priv          <= PRIV_M;
    mcycle        <= 64'b0;
    mscratch      <= 64'b0;
    mepc          <= 63'b0;
    mtval         <= 64'b0;
    mstatus_mie   <= 1'b0;
    mstatus_mpie  <= 1'b0;
    mstatus_mpp   <= 2'b00;
    mstatus_sie   <= 1'b0;
    mstatus_spie  <= 1'b0;
    mstatus_spp   <= 1'b0;
    mtvec         <= 64'b0;
    mie           <= 64'b0;
    mip_ssip      <= 1'b0;
    mip_stip      <= 1'b0;
    mip_seip      <= 1'b0;
    satp          <= 64'b0;
    medeleg       <= 64'b0;
    mideleg       <= 64'b0;
    stvec         <= 64'b0;
    sepc          <= 63'b0;
    scause        <= 64'b0;
    stval         <= 64'b0;
    sscratch      <= 64'b0;
  end else begin
    /* Update mcycle. */
    mcycle <= mcycle + 64'd1;
    /* Write to register. */
    /* Trap write (higher priority). */
    if (trap_wbus.wen) begin
      if (trap_wbus.priv == PRIV_M) begin
        mepc <= trap_wbus.pc[63:1];
        mcause <= trap_wbus.cause;
        mtval <= trap_wbus.tval;
        mstatus_mpie <= mstatus_mie;
        mstatus_mie  <= 1'b0;
        mstatus_mpp  <= priv;
        priv <= PRIV_M;
      end else begin
        sepc <= trap_wbus.pc[63:1];
        scause <= trap_wbus.cause;
        stval <= trap_wbus.tval;
        mstatus_spie <= mstatus_sie;
        mstatus_sie  <= 1'b0;
        mstatus_spp  <= priv[0];
        priv <= PRIV_S;
      end
    /* RET */
    end else if (exc_op.ret) begin
      if (exc_op.ret_type == RET_M) begin
        mstatus_mie  <= mstatus_mpie;
        mstatus_mpie <= 1'b1;
        mstatus_mpp  <= PRIV_U;
        priv         <= mstatus_mpp;
      end else begin
        mstatus_sie  <= mstatus_spie;
        mstatus_spie <= 1'b1;
        mstatus_spp  <= PRIV_U[0];
        priv         <= {1'b0, mstatus_spp};
      end

    /* Software write. */
    end else if (wbus_req.en) begin
      case (wbus_req.addr)
        CSR_MSCRATCH: mscratch <= wbus_req.data;
        CSR_MEPC:     mepc <= wbus_req.data[63:1];
        CSR_MCAUSE:   mcause <= wbus_req.data;
        CSR_MTVAL:    mtval <= wbus_req.data;
        CSR_MTVEC:    mtvec <= wbus_req.data;
        CSR_MIE:      mie <= wbus_req.data;
        CSR_MIP: begin
          mip_ssip <= wbus_req.data[1];
          mip_stip <= wbus_req.data[5];
          mip_seip <= wbus_req.data[9];
        end
        CSR_SATP:     satp <= wbus_req.data;
        CSR_MEDELEG:  medeleg <= wbus_req.data;
        CSR_MIDELEG:  mideleg <= wbus_req.data;
        CSR_STVEC:    stvec <= wbus_req.data;
        CSR_SEPC:     sepc <= wbus_req.data[63:1];
        CSR_SCAUSE:   scause <= wbus_req.data;
        CSR_STVAL:    stval <= wbus_req.data;
        CSR_SSCRATCH: sscratch <= wbus_req.data;
        CSR_MSTATUS: begin
          mstatus_mie     <= wbus_req.data[3];
          mstatus_mpie     <= wbus_req.data[7];
          mstatus_mpp <= wbus_req.data[12:11];
          mstatus_sie     <= wbus_req.data[1];
          mstatus_spie     <= wbus_req.data[5];
          mstatus_spp <= wbus_req.data[8];
        end
        CSR_SSTATUS: begin
          mstatus_sie     <= wbus_req.data[1];
          mstatus_spie     <= wbus_req.data[5];
          mstatus_spp <= wbus_req.data[8];
        end
        CSR_SIE: begin
          mie[9] <= wbus_req.data[9];
          mie[5] <= wbus_req.data[5];
          mie[1] <= wbus_req.data[1];
        end
        CSR_SIP: begin
          mip_ssip <= wbus_req.data[1];
        end
        default: ; 
      endcase
    end
  end
end

endmodule

`endif
