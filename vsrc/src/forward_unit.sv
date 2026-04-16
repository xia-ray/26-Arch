`ifndef __FORWARD_UNIT_SV
`define __FORWARD_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module forward_unit (
  input id_ex_t id_ex,
  /* Whatever the LSU is operating on. */
  input ex_ls_t ex_ls, 
  /* Whatever the WBU is operating on. */
  input ls_wb_t ls_wb, 
  /* Forwards to the EXU. */
  output fwd_t fwd1, fwd2
);

always_comb begin : fwd_logic
  fwd1 = '0;
  fwd2 = '0;

  /* rs1 Forwarding */
  if (ex_ls.wb_op.rd != '0 & id_ex.rs1 == ex_ls.wb_op.rd) begin
    fwd1.overwrite = 1'b1;
    fwd1.data = ex_ls.wb_data_rf;
  end else if (ls_wb.wb_op.rd != '0 & id_ex.rs1 == ls_wb.wb_op.rd) begin
    fwd1.overwrite = 1'b1;
    fwd1.data = ls_wb.wb_data_rf;
  end

  /* rs2 Forwarding */
  if (ex_ls.wb_op.rd != '0
      & !id_ex.ex_op.dr_op.use_csr
      & id_ex.rs2[4:0] == ex_ls.wb_op.rd) begin
    fwd2.overwrite = 1'b1;
    fwd2.data = ex_ls.wb_data_rf;
  end else if (ls_wb.wb_op.rd != '0
      & !id_ex.ex_op.dr_op.use_csr
      & id_ex.rs2[4:0] == ls_wb.wb_op.rd) begin
    fwd2.overwrite = 1'b1;
    fwd2.data = ls_wb.wb_data_rf;
  end
end

endmodule

`endif