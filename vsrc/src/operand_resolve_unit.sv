`ifndef __OPERAND_RESOLVE_UNIT_SV
`define __OPERAND_RESOLVE_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module operand_resolve_unit(
  /* From Register File */
  input creg_addr_t rs1, rs2,
  input word_t rdata1, rdata2,
  /* Forwarding */
  input fwd_t fwd_ls, fwd_wb,
  /* Output */
  output word_t op1, op2
);

always_comb begin
  op1 = rdata1;
  op2 = rdata2;
  if (fwd_wb.rs == rs1 && rs1 != 0) op1 = fwd_wb.data;
  if (fwd_wb.rs == rs2 && rs2 != 0) op2 = fwd_wb.data;
  if (fwd_ls.rs == rs1 && rs1 != 0) op1 = fwd_ls.data;
  if (fwd_ls.rs == rs2 && rs2 != 0) op2 = fwd_ls.data;
end

endmodule

`endif