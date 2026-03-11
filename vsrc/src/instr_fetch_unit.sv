`ifndef __IFU_SV
`define __IFU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

import common::*;

module instr_fetch_unit (
  /* PC */
  input addr_t curr_pc,
  output addr_t next_pc,
  /* IBus */
  output ibus_req_t ibus_req,
  input  ibus_resp_t ibus_res,
  /* Branch */
  input logic take_branch,
  input addr_t branch_pc,
  /* Output */
  output if_res_t res
);

always_comb begin : fetch_logic
    /* Drive instruction request bus. */
    ibus_req.valid = 1'b1;
    ibus_req.addr  = curr_pc;
    /* Next pc. */
    if (take_branch)
      next_pc = branch_pc; // branch
    else if (!ibus_res.addr_ok || !ibus_res.data_ok)
      next_pc = curr_pc; // stall
    else next_pc = curr_pc + 4; // sequential execution
    /* Instruction output. */
    if (take_branch)
      res.instr = NOP;  // ignore instruction currently from ibus
    else if (!ibus_res.addr_ok || !ibus_res.data_ok)
      res.instr = NOP; // stall
    else
      res.instr = ibus_res.data; // normal
    /* Metadata. */
    res.pc = curr_pc;
  end

endmodule

`endif
