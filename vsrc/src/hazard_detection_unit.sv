`ifndef __HAZARD_DETECTION_UNIT_SV
`define __HAZARD_DETECTION_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module hazard_detection_unit (
  /* Pipeline Register Outputs */
  input id_ex_t id_ex,
  input ex_ls_t ex_ls, 
  input ls_wb_t ls_wb, 
  /* Stall Signal */
  output logic stall
);


always_comb begin: hazard_detection
  stall = 1'b0;

  /* Register rs1 Load Use Hazard */
  if (ex_ls.wb_op.rd != '0
    & id_ex.rs1 == ex_ls.wb_op.rd
    & ex_ls.ls_op.ls_type == LS_LOAD) begin
    stall = 1'b1;
  end

  /* Register rs2 Load Use Hazard */
  if (ex_ls.wb_op.rd != '0
    & !id_ex.ex_op.dr_op.use_csr
    & id_ex.rs2[4:0] == ex_ls.wb_op.rd
    & ex_ls.ls_op.ls_type == LS_LOAD) begin
    stall = 1'b1;
  end

  /* CSR Hazard */
  if (ex_ls.wb_op.wcsr | ls_wb.wb_op.wcsr) stall = 1'b1;
end
  
endmodule

`endif