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
  output fwd_t fwd1, fwd2
);

  always_comb begin : fwd1_logic
    fwd1.flag = 1'b0;
    if (ex_in.rs1 != 5'b0) begin
      if (ls_in.wreg && (ls_in.rd == ex_in.rs1)) begin
        fwd1.flag = 1'b1;
        fwd1.data = ls_in.data;
      end else if (wb_in.wreg && (wb_in.rd == ex_in.rs1)) begin
        fwd1.flag = 1'b1;
        fwd1.data = wb_in.data;
      end
    end
  end

  always_comb begin : fwd2_logic
    fwd2.flag = 1'b0;
    if (ex_in.rs2 != 5'b0) begin
      if (ls_in.wreg && (ls_in.rd == ex_in.rs2)) begin
        fwd2.flag = 1'b1;
        fwd2.data = ls_in.data;
      end else if (wb_in.wreg && (wb_in.rd == ex_in.rs2)) begin
        fwd2.flag = 1'b1;
        fwd2.data = wb_in.data;
      end
    end
  end

endmodule

`endif