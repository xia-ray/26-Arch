`ifndef __FORWARD_UNIT_SV
`define __FORWARD_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module forward_unit (
  /* Whatever the EXU is operating on. */
  input ex_in_t ex_in, 
  /* Whatever the LSU is operating on. */
  input ls_in_t ls_in, 
  /* Whatever the WBU is operating on. */
  input wb_in_t wb_in, 
  /* Forwards to the EXU. */
  output fwd_t fwd_ls, fwd_wb
);

  always_comb begin : ls
    if (ls_in.wreg) begin
      fwd_ls.rs = ls_in.rd;
      fwd_ls.data = ls_in.data;
    end else begin
      fwd_ls.rs = '0;
      fwd_ls.data = '0;
    end
  end

  always_comb begin : wb
    if (wb_in.wreg) begin
      fwd_wb.rs = wb_in.rd;
      fwd_wb.data = wb_in.data;
    end else begin
      fwd_wb.rs = '0;
      fwd_wb.data = '0;
    end
  end

endmodule

`endif