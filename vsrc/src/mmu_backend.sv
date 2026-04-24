`ifndef __MMU_BACKEND_SV
`define __MMU_BACKEND_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

/**
 * Backend helper block for the MMU.
 *
 * This module provides PTW and physical memory helper APIs. The caller owns
 * the transaction sequencing.
 */
module mmu_backend (
  /* PTW Interface */
  input ptw_req_t ptw_req,
  output ptw_resp_t ptw_resp,
  /* Physical Memory Interface */
  input pmem_req_t pmem_req,
  output pmem_resp_t pmem_resp,
  /* Dependencies */
  output dbus_req_t bus_req,
  input dbus_resp_t bus_resp
);

always_comb begin : ptw_driver
  ptw_resp = '0;
  if (ptw_req.valid) begin
    ptw_resp.done = 1'b1;
    ptw_resp.paddr = ptw_req.vaddr;
  end
end

always_comb begin : pmem_driver
  bus_req = '0;
  pmem_resp = '0;

  if (pmem_req.valid) begin
    bus_req.valid = 1'b1;
    bus_req.addr = pmem_req.addr;
    if (pmem_req.src == MMU_SRC_DATA) begin
      bus_req.size = pmem_req.size;
      bus_req.strobe = pmem_req.strobe;
      bus_req.data = pmem_req.data;
    end else begin
      bus_req.size = MSIZE4;
      bus_req.strobe = '0;
      bus_req.data = '0;
    end

    if (bus_resp.addr_ok & bus_resp.data_ok) begin
      pmem_resp.done = 1'b1;
      pmem_resp.src = pmem_req.src;
      if (pmem_req.src == MMU_SRC_INSTR) begin
        pmem_resp.instr = pmem_req.addr[2] ? bus_resp.data[63:32]
                                           : bus_resp.data[31:0];
      end else begin
        pmem_resp.data = bus_resp.data;
      end
    end
  end
end

endmodule

`endif
