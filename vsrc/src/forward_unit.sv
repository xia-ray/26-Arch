`ifndef __FORWARD_UNIT_SV
`define __FORWARD_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module forward_unit (
  input ex_in_t ex_in,
  /* Whatever the LSU is operating on. */
  input ls_in_t ls_in, 
  /* Whatever the WBU is operating on. */
  input wb_in_t wb_in, 
  /* Forwards to the EXU. */
  output fwd_t fwd1, fwd2
);

always_comb begin : fwd_logic
  fwd1 = '0;
  fwd2 = '0;

  /* rs1 Forwarding */
  if (ls_in.wb_op.rd != '0 & ex_in.rs1 == ls_in.wb_op.rd) begin
    fwd1.overwrite = 1'b1;
    fwd1.data = ls_in.wb_data_rf;
  end else if (wb_in.wb_op.rd != '0 & ex_in.rs1 == wb_in.wb_op.rd) begin
    fwd1.overwrite = 1'b1;
    fwd1.data = wb_in.wb_data_rf;
  end

  /* rs2 Forwarding */
  if (ls_in.wb_op.rd != '0
      & !ex_in.ex_op.use_csr
      & ex_in.rs2[4:0] == ls_in.wb_op.rd) begin
    fwd2.overwrite = 1'b1;
    fwd2.data = ls_in.wb_data_rf;
  end else if (wb_in.wb_op.rd != '0
      & !ex_in.ex_op.use_csr
      & ex_in.rs2[4:0] == wb_in.wb_op.rd) begin
    fwd2.overwrite = 1'b1;
    fwd2.data = wb_in.wb_data_rf;
  end
end

endmodule

`endif