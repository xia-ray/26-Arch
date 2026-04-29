`ifndef __MMU_TLB_SV
`define __MMU_TLB_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module tlb #(
  int LOG_SIZE = 4
) (
  input logic clk, rst,
  input tlb_rbus_req_t rreq,
  output tlb_rbus_resp_t rresp,
  input tlb_wbus_t wbus
);

localparam int SIZE = 1 << LOG_SIZE;

function automatic logic entry_match(
  input tlb_entry_t entry,
  input logic [26:0] vpn
);
  begin
    if (entry.state == TLBE_EMPTY) return 1'b0;

    case (entry.state)
      TLBE_LEVEL2: return entry.vpn[26:18] == vpn[26:18];
      TLBE_LEVEL1: return entry.vpn[26:9] == vpn[26:9];
      default:     return entry.vpn == vpn;
    endcase
  end
endfunction

tlb_entry_t entries[SIZE];

logic r_hit;
logic [LOG_SIZE-1:0] r_idx;
tlb_entry_t r_entry;

logic [LOG_SIZE-1:0] w_idx;

assign r_idx = rreq.vpn[LOG_SIZE-1:0];
assign w_idx = wbus.vpn[LOG_SIZE-1:0];

always_comb begin : rbus_driver
  r_hit = 1'b0;
  r_entry = entries[r_idx];
  r_hit = entry_match(r_entry, rreq.vpn);

  rresp = '0;
  if (r_hit) begin
    rresp.ppn = r_entry.ppn;
    rresp.perm = r_entry.perm;
    rresp.state = r_entry.state;
  end
end

always_ff @(posedge clk) begin : wbus_driver
  if (rst) begin
    entries <= '{default: '0};
  end else if (wbus.state != TLBE_EMPTY) begin
    entries[w_idx] <= '{
      state: wbus.state,
      vpn:   wbus.vpn,
      ppn:   wbus.ppn,
      perm:  wbus.perm
    };
  end
end

endmodule

`endif
