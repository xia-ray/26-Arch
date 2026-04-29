`ifndef __MMU_BACKEND_SV
`define __MMU_BACKEND_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/csr.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;
import csr_pkg::*;

/**
 * Backend helper block for the MMU.
 *
 * This module arbitrates PTW reads and translated physical accesses on the
 * shared memory bus.
 */
module mmu_backend (
  input logic clk, rst,
  /* PTW Interface */
  input ptw_req_t ptw_req,
  output ptw_resp_t ptw_resp,
  /* Physical Memory Interface */
  input pmem_req_t pmem_req,
  output pmem_resp_t pmem_resp,
  /* Dependencies */
  input logic [43:0] ppn,
  input priv_t priv,
  input mstatus_t mstatus,
  output dbus_req_t bus_req,
  input dbus_resp_t bus_resp
);

dbus_req_t ptw_bus_req;
addr_t ptw_paddr;
pte_perm_t ptw_perm;
tlb_state_t ptw_state;
logic ptw_done;
exc_t ptw_exc;

ptw ptw_inst (
  .clk      (clk),
  .rst      (rst),
  .vaddr    (ptw_req.vaddr),
  .valid    (ptw_req.valid),
  .usage    (ptw_req.usage),
  .paddr    (ptw_paddr),
  .perm     (ptw_perm),
  .state    (ptw_state),
  .done     (ptw_done),
  .exc      (ptw_exc),
  .ppn      (ppn),
  .bus_req  (ptw_bus_req),
  .bus_resp (bus_resp)
);

always_comb begin : ptw_resp_driver
  ptw_resp = '0;
  if (ptw_exc.present) begin
    ptw_resp.exc = ptw_exc;
  end else if (ptw_done) begin
    ptw_resp.done = 1'b1;
    ptw_resp.paddr = ptw_paddr;
    ptw_resp.perm = ptw_perm;
    ptw_resp.state = ptw_state;
  end
end

always_comb begin : pmem_driver
  bus_req = '0;
  pmem_resp = '0;

  if (ptw_bus_req.valid) begin
    bus_req = ptw_bus_req;
  end else if (pmem_req.valid) begin
    bus_req.valid = 1'b1;
    bus_req.addr = pmem_req.addr;
    bus_req.size = pmem_req.size;
    bus_req.strobe = pmem_req.strobe;
    bus_req.data = pmem_req.data;

    if (bus_resp.addr_ok & bus_resp.data_ok) begin
      pmem_resp.done = 1'b1;
      pmem_resp.data = bus_resp.data;
    end
  end
end

endmodule

`endif
