`ifndef __FORWARDING_UNIT_SV
`define __FORWARDING_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

import common::*;

module forwarding_unit (
  /* Whatever the EXU is operating on. */
  input ex_req_t ex_req, 
  /* Whatever the LSU is operating on. */
  input ls_req_t ls_req, 
  /* Whatever the WBU is operating on. */
  input wb_req_t wb_req, 
  /* Forwards to the EXU. */
  output forward_flag_t forward_1,
  output forward_flag_t forward_2
);

  always_comb begin : fwd1_driver
    /* Check LSU. */
    if (ls_req.to_reg &&
      (ls_req.reg_addr != 5'b0) &&
      (ls_req.reg_addr == ex_req.rs1_addr)
    ) forward_1 = FORWARD_MEM;
    /* Check WBU. */
    else if (wb_req.en &&
      (wb_req.reg_dst != 5'b0) &&
      (wb_req.reg_dst == ex_req.rs1_addr)
    )
      forward_1 = FORWARD_WB;
    else forward_1 = FORWARD_NONE;
  end

  always_comb begin : fwd2_driver
    /* Check LSU. */
    if (ls_req.to_reg &&
      (ls_req.reg_addr != 5'b0) &&
      (ls_req.reg_addr == ex_req.rs2_addr)
    )
      forward_2 = FORWARD_MEM;
    /* Check WBU. */
    else if (wb_req.en &&
      (wb_req.reg_dst != 5'b0) &&
      (wb_req.reg_dst == ex_req.rs2_addr)
    )
      forward_2 = FORWARD_WB;
    else
      forward_2 = FORWARD_NONE;
  end

endmodule

`endif