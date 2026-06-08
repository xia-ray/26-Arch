`ifndef FRONTEND_INSTR_FETCH_SV
`define FRONTEND_INSTR_FETCH_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module instr_fetch (
    input logic clk_i,
    input logic rst_i,
    input logic ack_i,
    // pc
    input common::addr_t curr_pc_i,
    output logic pc_ack_o,
    // ibus
    output common::ibus_req_t ibus_req_o,
    input common::ibus_resp_t ibus_resp_i,
    // output
    output core_frontend_pkg::fetch_packet_t fetch_packet_o,
    output logic ready_o
);

  assign pc_ack_o   = ibus_resp_i.addr_ok & ibus_resp_i.data_ok & ack_i;
  assign ibus_req_o = '{valid: 1'b1, addr: curr_pc_i};

  always_ff @(posedge clk_i) begin : output_driver
    if (rst_i) begin
      ready_o <= 1'b0;
    end else begin
      if (ack_i) begin
        ready_o <= ibus_resp_i.addr_ok & ibus_resp_i.data_ok;
        fetch_packet_o <= '{instr_word: ibus_resp_i.data, pc: curr_pc_i};
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("instr_fetch", $sformatf(
                           "rst_i=%0b ack_i=%0b ready_o=%0b curr_pc_i=%016h pc_ack_o=%0b ibus_valid=%0b ibus_addr=%016h addr_ok=%0b data_ok=%0b data=%08h fetch_pc=%016h fetch_instr=%08h\n",
                           rst_i,
                           ack_i,
                           ready_o,
                           curr_pc_i,
                           pc_ack_o,
                           ibus_req_o.valid,
                           ibus_req_o.addr,
                           ibus_resp_i.addr_ok,
                           ibus_resp_i.data_ok,
                           ibus_resp_i.data,
                           fetch_packet_o.pc,
                           fetch_packet_o.instr_word
                           ));
  end

endmodule

`endif
