`ifndef FRONTEND_INSTR_FETCH_SV
`define FRONTEND_INSTR_FETCH_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/uni_com.sv"
`include "src/bi_com.sv"

module instr_fetch (
    input logic clk_i,
    input logic rst_i,
    // pc
    uni_com.dst pc_i,
    // ibus
    bi_com.req ibus,
    // output
    uni_com.src fetch_packet_o
);

  common::addr_t curr_pc;
  common::ibus_req_t ibus_req;
  common::u32 ibus_data;
  core_frontend_pkg::fetch_packet_t fetch_packet;

  assign curr_pc = common::addr_t'(pc_i.data);
  assign ibus_data = common::u32'(ibus.resp_data);
  assign ibus.req_data = ibus_req;

  assign pc_i.ack = ibus.accept & ibus.done & fetch_packet_o.ack;
  assign ibus.valid = pc_i.valid;
  assign ibus_req = '{valid: pc_i.valid, addr: curr_pc};

  always_ff @(posedge clk_i) begin : output_driver
    if (rst_i) begin
      fetch_packet_o.valid <= 1'b0;
    end else begin
      if (fetch_packet_o.ack) begin
        fetch_packet_o.valid <= ibus.accept & ibus.done;
        fetch_packet_o.data  <= fetch_packet;
      end
    end
  end

  always_comb begin : fetch_packet_driver
    fetch_packet = '{instr_word: ibus_data, pc: curr_pc};
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("instr_fetch", $sformatf(
                           "rst_i=%0b ack=%0b valid=%0b curr_pc=%016h pc_ack=%0b ibus_valid=%0b ibus_addr=%016h accept=%0b done=%0b data=%08h fetch_pc=%016h fetch_instr=%08h\n",
                           rst_i,
                           fetch_packet_o.ack,
                           fetch_packet_o.valid,
                           curr_pc,
                           pc_i.ack,
                           ibus.valid,
                           ibus_req.addr,
                           ibus.accept,
                           ibus.done,
                           ibus_data,
                           fetch_packet.pc,
                           fetch_packet.instr_word
                           ));
  end

endmodule

`endif
