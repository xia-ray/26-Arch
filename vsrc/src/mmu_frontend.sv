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
 * The frontend owns transaction sequencing and architectural access checks.
 * The backend/PTW only provides raw page-table translations and physical
 * memory access.
 */
module mmu_frontend (
  input logic clk, rst,
  output logic busy,
  input logic translate_instr,
  input logic translate_data,
  input priv_t instr_priv,
  input priv_t data_priv,
  input logic mxr,
  input logic sum,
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

function automatic word_t page_fault_cause(input mem_usage_t usage);
  case (usage)
    MEM_INSTR: return 64'd12;
    MEM_LOAD:  return 64'd13;
    default:   return 64'd15;
  endcase
endfunction

function automatic logic permit_access(
  input pte_perm_t perm,
  input mem_usage_t usage,
  input priv_t priv,
  input logic mxr_en,
  input logic sum_en
);
  logic can_read;
  begin
    can_read = perm.r || (mxr_en && perm.x);

    case (usage)
      MEM_INSTR: begin
        if (!perm.x) return 1'b0;
        if (priv == PRIV_U) return perm.u;
        if (priv == PRIV_S) return !perm.u;
        return 1'b1;
      end
      MEM_LOAD: begin
        if (!can_read) return 1'b0;
        if (priv == PRIV_U) return perm.u;
        if (priv == PRIV_S && perm.u) return sum_en;
        return 1'b1;
      end
      default: begin
        if (!perm.w) return 1'b0;
        if (priv == PRIV_U) return perm.u;
        if (priv == PRIV_S && perm.u) return sum_en;
        return 1'b1;
      end
    endcase
  end
endfunction

function automatic addr_t make_paddr(
  input tlb_state_t state,
  input logic [43:0] ppn,
  input addr_t vaddr
);
  case (state)
    TLBE_LEVEL2: return {8'b0, ppn[43:18], vaddr[29:0]};
    TLBE_LEVEL1: return {8'b0, ppn[43:9], vaddr[20:0]};
    default:     return {8'b0, ppn, vaddr[11:0]};
  endcase
endfunction

mmu_state_t state;

mem_usage_t active_usage;
addr_t active_vaddr;
word_t active_data;
msize_t active_size;
strobe_t active_strobe;
addr_t paddr;

logic issue_data;
logic issue_instr;
logic issue_valid;
logic issue_translate;
logic issue_canonical;
addr_t issue_vaddr;
mem_usage_t issue_usage;
exc_t issue_exc;

logic tlb_hit;
logic tlb_raw_hit;
logic tlb_perm_fault;
addr_t tlb_paddr;
tlb_rbus_req_t itlb_rreq, dtlb_rreq;
tlb_rbus_resp_t itlb_rresp, dtlb_rresp, tlb_rresp;
tlb_wbus_t itlb_wbus, dtlb_wbus;

logic ptw_perm_fault;
logic ptw_fault;
exc_t ptw_fault_exc;

assign busy = (state != MMU_IDLE);
assign issue_data = !busy && dreq.valid;
assign issue_instr = !busy && !dreq.valid && ireq.valid;

assign itlb_rreq = '{vpn: ireq.vaddr[38:12]};
assign dtlb_rreq = '{vpn: dreq.vaddr[38:12]};
assign tlb_rresp = issue_data ? dtlb_rresp : itlb_rresp;

tlb #(.LOG_SIZE(4)) itlb_inst (
  .clk(clk),
  .rst(rst),
  .rreq(itlb_rreq),
  .rresp(itlb_rresp),
  .wbus(itlb_wbus)
);

tlb #(.LOG_SIZE(4)) dtlb_inst (
  .clk(clk),
  .rst(rst),
  .rreq(dtlb_rreq),
  .rresp(dtlb_rresp),
  .wbus(dtlb_wbus)
);

always_comb begin : issue_driver
  issue_valid = issue_data || issue_instr;
  issue_translate = issue_data ? translate_data : translate_instr;
  issue_vaddr = issue_data ? dreq.vaddr : ireq.vaddr;
  issue_usage = MEM_INSTR;
  issue_exc = '0;
  tlb_raw_hit = issue_translate && (tlb_rresp.state != TLBE_EMPTY);
  tlb_paddr = make_paddr(tlb_rresp.state, tlb_rresp.ppn, issue_vaddr);
  tlb_perm_fault = 1'b0;
  tlb_hit = 1'b0;

  if (issue_data) begin
    issue_usage = (dreq.strobe == '0) ? MEM_LOAD : MEM_STORE;
  end

  /* Sv39 virtual addresses must be sign-extended from bit 38. */
  issue_canonical = !issue_translate ||
      (issue_vaddr == `SGNEXT(issue_vaddr, 39, 64));

  if (issue_valid && issue_translate && !issue_canonical) begin
    issue_exc = '{
      present: 1'b1,
      cause:   page_fault_cause(issue_usage),
      val:     issue_vaddr
    };
  end else if (issue_valid && issue_canonical && tlb_raw_hit) begin
    tlb_perm_fault =
        !permit_access(tlb_rresp.perm, issue_usage,
            issue_data ? data_priv : instr_priv, mxr, sum) ||
        !tlb_rresp.perm.a ||
        (issue_usage == MEM_STORE && !tlb_rresp.perm.d);

    if (tlb_perm_fault) begin
      issue_exc = '{
        present: 1'b1,
        cause:   page_fault_cause(issue_usage),
        val:     issue_vaddr
      };
    end else begin
      tlb_hit = 1'b1;
    end
  end
end

always_comb begin : ptw_result_driver
  ptw_perm_fault = 1'b0;
  ptw_fault = 1'b0;
  ptw_fault_exc = '0;

  if (state == MMU_TRANSLATE) begin
    if (ptw_resp.exc.present) begin
      ptw_fault = 1'b1;
      ptw_fault_exc = ptw_resp.exc;
    end else if (ptw_resp.done) begin
      ptw_perm_fault =
          !permit_access(ptw_resp.perm, active_usage,
              (active_usage == MEM_INSTR) ? instr_priv : data_priv, mxr, sum) ||
          !ptw_resp.perm.a ||
          (active_usage == MEM_STORE && !ptw_resp.perm.d);

      if (ptw_perm_fault) begin
        ptw_fault = 1'b1;
        ptw_fault_exc = '{
          present: 1'b1,
          cause:   page_fault_cause(active_usage),
          val:     active_vaddr
        };
      end
    end
  end
end

always_ff @(posedge clk) begin : frontend_fsm
  if (rst) begin
    state <= MMU_IDLE;
    active_usage <= MEM_INSTR;
    active_vaddr <= '0;
    active_data <= '0;
    active_size <= MSIZE1;
    active_strobe <= '0;
    paddr <= '0;
  end else begin
    case (state)
      MMU_IDLE: begin
        /*
         * Accept one frontend request. Data has priority over instruction
         * fetch, matching issue_data/issue_instr above.
         */
        if (issue_valid && issue_canonical && !issue_exc.present) begin
          active_usage <= issue_usage;
          active_vaddr <= issue_vaddr;
          active_data <= dreq.data;
          active_size <= dreq.size;
          active_strobe <= dreq.strobe;

          if (!issue_translate) begin
            /*
             * Bare/M-mode bypass: the incoming address is already physical.
             */
            paddr <= issue_vaddr;
            state <= MMU_ACCESS;
          end else if (tlb_hit) begin
            /*
             * TLB hit: skip the PTW and go directly to physical memory.
             */
            paddr <= tlb_paddr;
            state <= MMU_ACCESS;
          end else begin
            /*
             * TLB miss: hold the latched request and ask the PTW for a leaf
             * PTE. Permission validation happens when the PTW responds.
             */
            state <= MMU_TRANSLATE;
          end
        end
      end

      MMU_TRANSLATE: begin
        /*
         * The PTW reports structural page-table faults directly. Otherwise,
         * the frontend checks the returned leaf permissions for the active
         * instruction/load/store access.
         */
        if (ptw_fault) begin
          state <= MMU_IDLE;
        end else if (ptw_resp.done) begin
          paddr <= ptw_resp.paddr;
          state <= MMU_ACCESS;
        end
      end

      MMU_ACCESS: begin
        /*
         * Physical memory is the final serialized operation. Once it returns
         * either data or an exception, the frontend can accept a new request.
         */
        if (pmem_resp.done || pmem_resp.exc.present) begin
          state <= MMU_IDLE;
        end
      end

      default: begin
        /*
         * Defensive recovery for X/invalid state encodings in simulation.
         */
        state <= MMU_IDLE;
      end
    endcase
  end
end

always_comb begin : tlb_wbus_driver
  itlb_wbus = '0;
  dtlb_wbus = '0;

  if (state == MMU_TRANSLATE && ptw_resp.done && !ptw_fault) begin
    if (active_usage == MEM_INSTR) begin
      itlb_wbus = '{
        state: ptw_resp.state,
        vpn:   active_vaddr[38:12],
        ppn:   ptw_resp.paddr[55:12],
        perm:  ptw_resp.perm
      };
    end else begin
      dtlb_wbus = '{
        state: ptw_resp.state,
        vpn:   active_vaddr[38:12],
        ppn:   ptw_resp.paddr[55:12],
        perm:  ptw_resp.perm
      };
    end
  end
end

always_comb begin : ptw_req_driver
  ptw_req = '0;

  if (state == MMU_TRANSLATE) begin
    ptw_req.valid = 1'b1;
    ptw_req.vaddr = active_vaddr;
    ptw_req.usage = active_usage;
  end
end

always_comb begin : pmem_req_driver
  pmem_req = '0;

  if (state == MMU_ACCESS) begin
    pmem_req.valid = 1'b1;
    pmem_req.addr = paddr;

    if (active_usage == MEM_INSTR) begin
      pmem_req.size = MSIZE4;
      pmem_req.strobe = '0;
      pmem_req.data = '0;
    end else begin
      pmem_req.size = active_size;
      pmem_req.strobe = active_strobe;
      pmem_req.data = active_data;
    end
  end
end

always_comb begin : resp_driver
  iresp = '0;
  dresp = '0;

  if (issue_exc.present) begin
    if (issue_data) begin
      dresp.exc = issue_exc;
    end else begin
      iresp.exc = issue_exc;
    end
  end

  if (state == MMU_TRANSLATE && ptw_fault) begin
    if (active_usage == MEM_INSTR) begin
      iresp.done = 1'b1;
      iresp.exc = ptw_fault_exc;
    end else begin
      dresp.done = 1'b1;
      dresp.exc = ptw_fault_exc;
    end
  end

  if (state == MMU_ACCESS && pmem_resp.done) begin
    if (active_usage == MEM_INSTR) begin
      iresp.done = 1'b1;
      iresp.exc = pmem_resp.exc;
      iresp.instr = paddr[2] ? pmem_resp.data[63:32] : pmem_resp.data[31:0];
    end else begin
      dresp.done = 1'b1;
      dresp.exc = pmem_resp.exc;
      dresp.data = pmem_resp.data;
    end
  end

  if (state == MMU_ACCESS && pmem_resp.exc.present) begin
    if (active_usage == MEM_INSTR) begin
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
