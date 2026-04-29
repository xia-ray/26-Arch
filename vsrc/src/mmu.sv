`ifndef __MMU_SV
`define __MMU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/csr.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;
import csr_pkg::*;

module mmu (
  input logic clk, rst,
  /* Interface */
  output logic busy,
  input mmu_ireq_t ireq,
  output mmu_iresp_t iresp,
  input mmu_dreq_t dreq,
  output mmu_dresp_t dresp,
  /* Dependencies */
  input csr_mmu_rbus_t csr_bus,
  output dbus_req_t preq,
  input dbus_resp_t presp
);

ptw_req_t ptw_req;
ptw_resp_t ptw_resp;
pmem_req_t pmem_req;
pmem_resp_t pmem_resp;

priv_t data_priv;
logic translate_instr;
logic translate_data;

assign data_priv = csr_bus.mstatus.mprv ? priv_t'(csr_bus.mstatus.mpp) :
                                          csr_bus.priv;

assign translate_instr = (csr_bus.priv != PRIV_M) &&
                         (csr_bus.satp.mode == SATP_MODE_SV39);
assign translate_data = (data_priv != PRIV_M) &&
                        (csr_bus.satp.mode == SATP_MODE_SV39);

mmu_frontend frontend_inst (
  .clk(clk),
  .rst(rst),
  .busy(busy),
  .translate_instr(translate_instr),
  .translate_data(translate_data),
  .instr_priv(csr_bus.priv),
  .data_priv(data_priv),
  .mxr(csr_bus.mstatus.mxr),
  .sum(csr_bus.mstatus.sum),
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
  .clk(clk),
  .rst(rst),
  .ptw_req(ptw_req),
  .ptw_resp(ptw_resp),
  .pmem_req(pmem_req),
  .ppn(csr_bus.satp.ppn),
  .priv(csr_bus.priv),
  .mstatus(csr_bus.mstatus),
  .pmem_resp(pmem_resp),
  .bus_req(preq),
  .bus_resp(presp)
);

endmodule

`endif
