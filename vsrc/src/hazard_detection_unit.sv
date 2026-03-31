`ifndef __HAZARD_DETECTION_UNIT_SV
`define __HAZARD_DETECTION_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module hazard_detection_unit (
  /* Whatever the EXU is operating on. */
  input ex_in_t ex_in,
  /* Whatever the LSU is operating on. */
  input ls_in_t ls_in, 
  /* Whatever the WBU is operating on. */
  input wb_in_t wb_in, 
  /* Stall Signal */
  output logic stall
);


always_comb begin: hazard_detection
  stall = 1'b0;

  /* Register rs1 Load Use Hazard */
  if (ls_in.wb_op.rd != '0
    & ex_in.rs1 == ls_in.wb_op.rd
    & ls_in.ls_op.ls_type == LS_LOAD) begin
    stall = 1'b1;
  end

  /* Register rs2 Load Use Hazard */
  if (ls_in.wb_op.rd != '0
    & !ex_in.ex_op.use_csr
    & ex_in.rs2[4:0] == ls_in.wb_op.rd
    & ls_in.ls_op.ls_type == LS_LOAD) begin
    stall = 1'b1;
  end

  /* CSR Hazard */
  if (ls_in.wb_op.wcsr | wb_in.wb_op.wcsr) stall = 1'b1;
end
  
endmodule

`endif