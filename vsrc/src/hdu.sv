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
  output logic stall_til_exu, stall_til_lsu, stall_til_wbu
);


always_comb begin: hazard_detection
  stall_til_exu = 1'b0;
  stall_til_lsu = 1'b0;
  stall_til_wbu = 1'b0;

  /* Register rs1 Load Use Hazard */
  if (ex_ls.wb_op.rd != '0
    & id_ex.rs1 == ex_ls.wb_op.rd
    & ex_ls.ls_op.ls_type == LS_LOAD) begin
    stall_til_exu = 1'b1;
    `UNIT_LOG("HDU", $sformatf("Stall due to Load-Use on rs1 (%x)", id_ex.rs1))
  end

  /* Register rs2 Load Use Hazard */
  if (ex_ls.wb_op.rd != '0
    & !id_ex.ex_op.dr_op.use_csr
    & id_ex.rs2[4:0] == ex_ls.wb_op.rd
    & ex_ls.ls_op.ls_type == LS_LOAD) begin
    stall_til_exu = 1'b1;
    `UNIT_LOG("HDU", $sformatf("Stall due to Load-Use on rs2 (%x)", id_ex.rs2[4:0]))
  end

  /* CSR Hazard */
  if (ex_ls.wb_op.wcsr) begin
    stall_til_exu = 1'b1;
    `UNIT_LOG("HDU", $sformatf("Stall due to CSR hazard. ex_ls.wcsr=%b ls_wb.wcsr=%b", ex_ls.wb_op.wcsr, ls_wb.wb_op.wcsr))
  end
  if (ls_wb.wb_op.wcsr) begin
    stall_til_lsu = 1'b1;
    `UNIT_LOG("HDU", $sformatf("Stall due to CSR hazard. ex_ls.wcsr=%b ls_wb.wcsr=%b", ex_ls.wb_op.wcsr, ls_wb.wb_op.wcsr))
    $fatal(1, "STOP");
  end
end
  
endmodule

`endif
