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
  /* Redirection */
  input logic rd_signal,
  input addr_t rd_dst_signal,
  output logic ack_rd_signal,
  /* Output */
  output if_out_t out,
  logic except
);

always_comb begin: ibus_driver
  ibus_req.valid = 1'b1;
  ibus_req.addr  = curr_pc;
end

always_comb begin: pc_driver
  ack_rd_signal = 1'b0;
  if (!ibus_resp.addr_ok || !ibus_resp.data_ok) // wait for ibus
    next_pc = curr_pc;
  else if (rd_signal) begin
    next_pc = rd_dst_signal;
    ack_rd_signal = 1'b1;
  end else
    next_pc = curr_pc + 4; // sequential execution
end

always_comb begin : output_driver
  except = 1'b0; // ibus stall is not considered a exception
  out = IFDEFAULT;
  /* Discard instruction if branch. */
  if (ibus_resp.addr_ok & ibus_resp.data_ok & !rd_signal) begin
    out.instr = ibus_resp.data;
    out.pc = curr_pc;
  end
end

endmodule

`endif
