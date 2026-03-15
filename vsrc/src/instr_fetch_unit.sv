`ifndef __IFU_SV
`define __IFU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module instr_fetch_unit (
  /* PC */
  input addr_t curr_pc,
  output addr_t next_pc,
  /* IBus */
  output ibus_req_t ibus_req,
  input  ibus_resp_t ibus_resp,
  /* Freeze */
  input logic freeze,
  /* Branch */
  input logic take_branch,
  input addr_t branch_pc,
  /* Output */
  output if_out_t out,
  logic except
);

always_comb begin: ibus_driver
  ibus_req.valid = 1'b1;
  ibus_req.addr  = curr_pc;
end

always_comb begin: pc_driver
  if (take_branch)
    next_pc = branch_pc; // branch
  else if (freeze || !ibus_resp.addr_ok || !ibus_resp.data_ok)
    next_pc = curr_pc; // stall
  else
    next_pc = curr_pc + 4; // sequential execution
end

always_comb begin : output_driver
  except = 1'b0; // ibus stall is not considered a exception
  if (!take_branch && ibus_resp.addr_ok && ibus_resp.data_ok) begin
    out.instr = ibus_resp.data;
    out.pc = curr_pc;
  end else out = IFDEFAULT;
end

endmodule

`endif
