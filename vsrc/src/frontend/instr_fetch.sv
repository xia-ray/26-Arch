`ifndef __FRONTEND_INSTR_FETCH_SV
`define __FRONTEND_INSTR_FETCH_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module instr_fetch (
  input logic clk, rst,
  input logic ack,
  // pc
  input common::addr_t curr_pc,
  output logic pc_ack,
  // ibus
  output common::ibus_req_t ibus_req,
  input common::ibus_resp_t ibus_resp,
  // output
  output core_frontend_pkg::fetch_packet_t fetch_packet,
  output logic ready
);

assign pc_ack = ibus_resp.addr_ok & ibus_resp.data_ok & ack;
assign ibus_req = '{
  valid:  1'b1,
  addr:   curr_pc
};

always_ff @(posedge clk) begin : output_driver
  if (rst) begin
    ready <= 1'b0;
  end else begin
    if (ack) begin
      ready <= ibus_resp.addr_ok & ibus_resp.data_ok;
      fetch_packet <= '{
        instr_word: ibus_resp.data,
        pc: curr_pc
      };
    end
  end
end

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("instr_fetch", $sformatf(
    "rst=%0b ack=%0b ready=%0b curr_pc=%016h pc_ack=%0b ibus_valid=%0b ibus_addr=%016h addr_ok=%0b data_ok=%0b data=%08h fetch_pc=%016h fetch_instr=%08h\n",
    rst, ack, ready, curr_pc, pc_ack, ibus_req.valid, ibus_req.addr,
    ibus_resp.addr_ok, ibus_resp.data_ok, ibus_resp.data,
    fetch_packet.pc, fetch_packet.instr_word));
end

endmodule

`endif
