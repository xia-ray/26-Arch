`ifndef __REGISTER_FILE_SV
`define __REGISTER_FILE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module reg_file (
  input logic clk, rst, // rst doesn't do anything
  /* Read (Instant) */
  input rrbus_req_t rbus_req,
  output rrbus_resp_t rbus_resp,
  /* Write (Synchronized) */
  input rwbus_req_t wbus_req
);

word_t reg_data[31:1];
assign rbus_resp.data1 = (rbus_req.addr1 != 5'b0) ? reg_data[rbus_req.addr1] :
                                                     64'b0;
assign rbus_resp.data2 = (rbus_req.addr2 != 5'b0) ? reg_data[rbus_req.addr2] :
                                                     64'b0;
always_ff @(posedge clk) begin : wbus_driver
  if (wbus_req.en && wbus_req.addr != 5'b0) begin
    reg_data[wbus_req.addr] <= wbus_req.data;
  end
end
  
endmodule

`endif