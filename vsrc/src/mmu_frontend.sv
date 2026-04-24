`ifndef __MMU_FRONTEND_SV
`define __MMU_FRONTEND_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

/**
 * Frontend for the MMU.
 *
 * The frontend owns arbitration and transaction sequencing.
 *
 * Conflicting instruction/data requests are resolved here with DATA priority.
 * Requests are expected to remain stable while the MMU is busy.
 */
module mmu_frontend (
  input logic clk, rst,
  output logic busy,
  /* Interface */
  input mmu_ireq_t ireq,
  output mmu_iresp_t iresp,
  input mmu_dreq_t dreq,
  output mmu_dresp_t dresp,
  /* Backend Helpers */
  output ptw_req_t ptw_req,
  input ptw_resp_t ptw_resp,
  output pmem_req_t pmem_req,
  input pmem_resp_t pmem_resp
);

typedef enum logic [1:0] {
  MMU_IDLE,
  MMU_TRANSLATE,
  MMU_ACCESS
} mmu_state_t;

mmu_state_t state, state_nxt;
mmu_src_t active_src, active_src_nxt;
addr_t paddr, paddr_nxt;

logic tlb_hit;
logic issue_data;
logic issue_instr;

assign tlb_hit = 1'b0;
assign issue_data = !busy && dreq.valid;
assign issue_instr = !busy && !dreq.valid && ireq.valid;

always_ff @(posedge clk) begin : state_reg
  if (rst) begin
    state <= MMU_IDLE;
    active_src <= MMU_SRC_INSTR;
    paddr <= '0;
  end else begin
    state <= state_nxt;
    active_src <= active_src_nxt;
    paddr <= paddr_nxt;
  end
end

always_comb begin : state_driver
  state_nxt = state;
  active_src_nxt = active_src;
  paddr_nxt = paddr;

  case (state)
    MMU_IDLE: begin
      if (issue_data) begin
        active_src_nxt = MMU_SRC_DATA;
        if (tlb_hit) begin
          paddr_nxt = dreq.vaddr;
          state_nxt = MMU_ACCESS;
        end else begin
          state_nxt = MMU_TRANSLATE;
        end
      end else if (issue_instr) begin
        active_src_nxt = MMU_SRC_INSTR;
        if (tlb_hit) begin
          paddr_nxt = ireq.vaddr;
          state_nxt = MMU_ACCESS;
        end else begin
          state_nxt = MMU_TRANSLATE;
        end
      end
    end
    MMU_TRANSLATE: begin
      if (ptw_resp.done || ptw_resp.exc.present) begin
        if (!ptw_resp.exc.present) begin
          paddr_nxt = ptw_resp.paddr;
          state_nxt = MMU_ACCESS;
        end else begin
          state_nxt = MMU_IDLE;
        end
      end
    end
    MMU_ACCESS: begin
      if (pmem_resp.done || pmem_resp.exc.present) begin
        state_nxt = MMU_IDLE;
      end
    end
    default: begin
      state_nxt = MMU_IDLE;
    end
  endcase
end

always_comb begin : helper_driver
  ptw_req = '0;
  pmem_req = '0;

  if (state == MMU_TRANSLATE) begin
    ptw_req.valid = 1'b1;
    ptw_req.vaddr = (active_src == MMU_SRC_DATA) ? dreq.vaddr : ireq.vaddr;
  end

  if (state == MMU_ACCESS) begin
    pmem_req.valid = 1'b1;
    pmem_req.src = active_src;
    pmem_req.addr = paddr;
    if (active_src == MMU_SRC_DATA) begin
      pmem_req.size = dreq.size;
      pmem_req.strobe = dreq.strobe;
      pmem_req.data = dreq.data;
    end else begin
      pmem_req.size = MSIZE4;
      pmem_req.strobe = '0;
      pmem_req.data = '0;
    end
  end
end

always_comb begin : resp_driver
  busy = (state != MMU_IDLE);
  iresp = '0;
  dresp = '0;

  if (state == MMU_TRANSLATE && ptw_resp.exc.present) begin
    if (active_src == MMU_SRC_INSTR) begin
      iresp.done = 1'b1;
      iresp.exc = ptw_resp.exc;
    end else begin
      dresp.done = 1'b1;
      dresp.exc = ptw_resp.exc;
    end
  end

  if (state == MMU_ACCESS && pmem_resp.done) begin
    if (active_src == MMU_SRC_INSTR) begin
      iresp.done = 1'b1;
      iresp.exc = pmem_resp.exc;
      iresp.instr = pmem_resp.instr;
    end else begin
      dresp.done = 1'b1;
      dresp.exc = pmem_resp.exc;
      dresp.data = pmem_resp.data;
    end
  end

  if (state == MMU_ACCESS && pmem_resp.exc.present) begin
    if (active_src == MMU_SRC_INSTR) begin
      iresp.done = 1'b1;
      iresp.exc = pmem_resp.exc;
    end else begin
      dresp.done = 1'b1;
      dresp.exc = pmem_resp.exc;
    end
  end
end

endmodule

`endif
