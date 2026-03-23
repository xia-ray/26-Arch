`ifndef __BRANCH_UNIT_SV
`define __BRANCH_UNIT_SV

`ifdef verilator
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;
module branch_unit (
  /* Request */
  input br_req_t req,
  /* Output */
  output logic br,
  output addr_t br_dst
);

always_comb begin : output_driver
  br = 1'b0;
  br_dst = req.dst;
  case (req.op)
    BR_NONE:  br = 1'b0;
    BR_JUMP:  br = 1'b1;
    BR_BEQ:   br = (req.rdata1 == req.rdata2);
    BR_BNE:   br = !(req.rdata1 == req.rdata2);
    BR_BLT:   br = ($signed(req.rdata1) < $signed(req.rdata2));
    BR_BGE:   br = ($signed(req.rdata1) >= $signed(req.rdata2));
    BR_BLTU:  br = (req.rdata1 < req.rdata2);
    BR_BGEU:  br = (req.rdata1 >= req.rdata2);
  endcase
end
  
endmodule

`endif