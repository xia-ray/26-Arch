`ifndef __MMU_PTW_SV
`define __MMU_PTW_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

typedef enum u2 {
  PTW_IDLE   = 2'b00,
  PTW_LEVEL2 = 2'b11,
  PTW_LEVEL1 = 2'b10,
  PTW_LEVEL0 = 2'b01
} ptw_status_t;

typedef struct packed {
  u10 _;
  logic [25:0] ppn2;
  u9 ppn1, ppn0;
  u2 rsw;
  logic d, a, g, u, x, w, r, v;
} pte_t;

module ptw (
  input logic clk, rst,
  /* Input */
  input addr_t vaddr,
  input logic valid,
  input mem_usage_t usage,
  /* Output */
  output addr_t paddr,
  output pte_perm_t perm,
  output tlb_state_t state,
  output logic done,
  output exc_t exc,
  /* Dependency */
  input logic [43:0] ppn,
  output dbus_req_t bus_req,
  input dbus_resp_t bus_resp
);

function automatic u9 vpn2(input addr_t in_vaddr);
  return in_vaddr[38:30];
endfunction

function automatic u9 vpn1(input addr_t in_vaddr);
  return in_vaddr[29:21];
endfunction

function automatic u9 vpn0(input addr_t in_vaddr);
  return in_vaddr[20:12];
endfunction

function automatic u12 page_offset(input addr_t in_vaddr);
  return in_vaddr[11:0];
endfunction

function automatic dbus_req_t pte_req(input logic [43:0] table_ppn, input u9 vpn);
  return '{
    valid:  1'b1,
    addr:   addr_t'({8'b0, table_ppn, 12'b0} + {{52{1'b0}}, vpn, 3'b0}),
    size:   MSIZE8,
    strobe: '0,
    data:   '0
  };
endfunction

function automatic word_t page_fault_cause(
  input mem_usage_t in_usage
);
  case (in_usage)
    MEM_INSTR: return 64'd12;
    MEM_LOAD:  return 64'd13;
    default:   return 64'd15;
  endcase
endfunction

function automatic logic superpage_misaligned(
  input ptw_status_t level,
  input pte_t pte
);
  case (level)
    PTW_LEVEL2: return (pte.ppn1 != '0) || (pte.ppn0 != '0);
    PTW_LEVEL1: return (pte.ppn0 != '0);
    default:    return 1'b0;
  endcase
endfunction

ptw_status_t status;
logic [43:0] table_ppn;
addr_t walk_vaddr;
mem_usage_t walk_usage;

pte_t curr_pte;
u9 curr_vpn;
logic pte_valid;
logic pte_leaf;
logic pte_fault;
logic reserved_fault;

assign curr_pte = pte_t'(bus_resp.data);
assign curr_vpn = (status == PTW_LEVEL2) ? vpn2(walk_vaddr) :
                  (status == PTW_LEVEL1) ? vpn1(walk_vaddr) :
                                           vpn0(walk_vaddr);
assign pte_valid = curr_pte.v && !(curr_pte.w && !curr_pte.r);
assign pte_leaf = curr_pte.r || curr_pte.x;
assign reserved_fault = curr_pte._ != '0;
assign pte_fault = reserved_fault ||
    !pte_valid ||
    (pte_leaf && superpage_misaligned(status, curr_pte)) ||
    (!pte_leaf && status == PTW_LEVEL0);

always_ff @(posedge clk) begin
  if (rst) begin
    status <= PTW_IDLE;
    table_ppn <= '0;
    walk_vaddr <= '0;
    walk_usage <= MEM_INSTR;
  end else if (status == PTW_IDLE) begin
    if (valid) begin
      // Start a new Sv39 walk from the root page table in satp.ppn.
      status <= PTW_LEVEL2;
      table_ppn <= ppn;
      walk_vaddr <= vaddr;
      walk_usage <= usage;
    end
  end else if (bus_resp.addr_ok & bus_resp.data_ok) begin
    if (pte_fault || pte_leaf) begin
      // A leaf or a fault finishes the walk. The response block reports which.
      status <= PTW_IDLE;
    end else begin
      // Non-leaf PTE: descend into the child page table.
      table_ppn <= {curr_pte.ppn2, curr_pte.ppn1, curr_pte.ppn0};
      case (status)
        PTW_LEVEL2: status <= PTW_LEVEL1;
        PTW_LEVEL1: status <= PTW_LEVEL0;
        default:    status <= PTW_IDLE;
      endcase
    end
  end
end

always_comb begin
  bus_req = '0;
  if (status == PTW_IDLE) begin
    if (valid) begin
      // Issue the root-level PTE read immediately when a walk is requested.
      bus_req = pte_req(ppn, vpn2(vaddr));
    end
  end else begin
    // While walking, one outstanding PTE read corresponds to the current level.
    bus_req = pte_req(table_ppn, curr_vpn);
  end
end

always_comb begin
  done = 1'b0;
  paddr = '0;
  perm = '0;
  state = TLBE_EMPTY;
  exc = '0;

  if (status != PTW_IDLE && bus_resp.addr_ok & bus_resp.data_ok) begin
    if (pte_fault) begin
      exc = '{
        present: 1'b1,
        cause:   page_fault_cause(walk_usage),
        val:     walk_vaddr
      };
    end else if (pte_leaf) begin
      done = 1'b1;
      perm = '{
        r: curr_pte.r,
        w: curr_pte.w,
        x: curr_pte.x,
        u: curr_pte.u,
        a: curr_pte.a,
        d: curr_pte.d
      };
      state = tlb_state_t'(status);
      // Superpage leaves inherit lower physical page-number fields from the
      // original virtual page number.
      case (status)
        PTW_LEVEL2:
          paddr = {8'b0, curr_pte.ppn2, vpn1(walk_vaddr), vpn0(walk_vaddr),
                   page_offset(walk_vaddr)};
        PTW_LEVEL1:
          paddr = {8'b0, curr_pte.ppn2, curr_pte.ppn1, vpn0(walk_vaddr),
                   page_offset(walk_vaddr)};
        default:
          paddr = {8'b0, curr_pte.ppn2, curr_pte.ppn1, curr_pte.ppn0,
                   page_offset(walk_vaddr)};
      endcase
    end
  end
end

endmodule

`endif
