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

/* Registers */
word_t mscratch;
word_t mhartid;
word_t mcycle;
u64 mepc;
word_t mcause;
word_t mtval;
mstatus_t mstatus;
word_t mtvec;
word_t mie;
word_t mip;
satp_t satp;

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
    mie           <= 64'b0;
    mip           <= 64'b0;
    satp          <= '0;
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
        CSR_MIE:      mie <= wbus_req.data;
        CSR_MIP:      mip <= wbus_req.data & MIP_MASK;
        CSR_SATP:     satp <= satp_t'(wbus_req.data);
        CSR_MSTATUS:  mstatus <= mstatus_t'(wbus_req.data & MSTATUS_MASK);
        default:      ;
      endcase
    end
  end
end

endmodule

`endif
