`ifndef __MMU_SV
`define __MMU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module mmu (
  input logic clk, rst,
  /* Interface */
  output logic busy,
  input mmu_ireq_t ireq,
  output mmu_iresp_t iresp,
  input mmu_dreq_t dreq,
  output mmu_dresp_t dresp,
  /* Dependencies */
  output dbus_req_t preq,
  input dbus_resp_t presp
);

ptw_req_t ptw_req;
ptw_resp_t ptw_resp;
pmem_req_t pmem_req;
pmem_resp_t pmem_resp;

mmu_frontend frontend_inst (
  .clk(clk),
  .rst(rst),
  .busy(busy),
  .ireq(ireq),
  .iresp(iresp),
  .dreq(dreq),
  .dresp(dresp),
  .ptw_req(ptw_req),
  .ptw_resp(ptw_resp),
  .pmem_req(pmem_req),
  .pmem_resp(pmem_resp)
);

mmu_backend backend_inst (
  .ptw_req(ptw_req),
  .ptw_resp(ptw_resp),
  .pmem_req(pmem_req),
  .pmem_resp(pmem_resp),
  .bus_req(preq),
  .bus_resp(presp)
);

endmodule

`endif
