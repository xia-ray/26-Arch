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
  CSR_SATP      = 12'h180  // R & W & satp[63:60] for MMU mode
} csr_reg_t;

module csr_file (
  input logic clk, rst,
  /* Read (Combinational) */
  input csr_rbus_req_t rbus_req,
  output csr_rbus_resp_t rbus_resp,
  /* Write (Synchronized) */
  input csr_wbus_req_t wbus_req,
  /* Trap Bus */
  output csr_trap_rbus_t trap_rbus,
  input csr_trap_wbus_t trap_wbus,
  /* Ret Bus */
  input logic mret
);

/* Registers */
word_t mscratch;
word_t mhartid;
word_t mcycle;
logic[62:0] mepc; // [0] = 0
word_t mcause;
word_t mtval;
logic mstatus_mie, mstatus_mpie; u2 mstatus_mpp;
word_t mstatus;
assign mstatus = {51'b0, mstatus_mpp, 3'b0, mstatus_mpie, 3'b0, mstatus_mie,
                  3'b0};
word_t mtvec;
word_t mie;
word_t mip;
word_t satp;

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
    default:      rbus_resp.data = '0;
  endcase
end

always_comb begin: trap_rbus_driver
  trap_rbus.mtvec = mtvec;
  trap_rbus.mepc = {mepc, 1'b0};
  trap_rbus.mstatus = mstatus;
  trap_rbus.mie = mie;
  trap_rbus.mip = mip;
end

always_ff @(posedge clk) begin: wbus_driver
  /* Reset */
  if (rst) begin
    mcycle        <= 64'b0;
    mscratch      <= 64'b0;
    mepc          <= 63'b0;
    mtval         <= 64'b0;
    mstatus_mie     <= 1'b0;
    mstatus_mpie     <= 1'b0;
    mstatus_mpp <= 2'b00;
    mtvec         <= 64'b0;
    mie           <= 64'b0;
    mip           <= 64'b0;
    satp          <= 64'b0;
  end else begin
    /* Update mcycle. */
    mcycle <= mcycle + 64'd1;
    /* Write to register. */
    /* Trap write (higher priority). */
    if (trap_wbus.wen) begin
      mepc <= trap_wbus.pc[63:1];
      mcause <= trap_wbus.cause;
      mtval <= trap_wbus.tval;
      mstatus_mpie <= mstatus_mie;
      mstatus_mie  <= 1'b0;
      mstatus_mpp  <= 2'b11;
    /* MRET */
    end else if (mret) begin
      mstatus_mie  <= mstatus_mpie;
      mstatus_mpie <= 1'b1;
      mstatus_mpp  <= 2'b00;
    /* Software write. */
    end else if (wbus_req.en) begin
      case (wbus_req.addr)
        CSR_MSCRATCH: mscratch <= wbus_req.data;
        CSR_MEPC:     mepc <= wbus_req.data[63:1];
        CSR_MCAUSE:   mcause <= wbus_req.data;
        CSR_MTVAL:    mtval <= wbus_req.data;
        CSR_MTVEC:    mtvec <= wbus_req.data;
        CSR_MIE:      mie <= wbus_req.data;
        CSR_MIP:      mip <= wbus_req.data;
        CSR_SATP:     satp <= wbus_req.data;
        CSR_MSTATUS: begin
          mstatus_mie     <= wbus_req.data[3];
          mstatus_mpie     <= wbus_req.data[7];
          mstatus_mpp <= wbus_req.data[12:11];
        end
        default: ; 
      endcase
    end
  end
end

endmodule

`endif
