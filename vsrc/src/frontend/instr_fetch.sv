`ifndef FRONTEND_INSTR_FETCH_SV
`define FRONTEND_INSTR_FETCH_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/pipeline_com.sv"
`include "src/bi_com.sv"

module instr_fetch (
    input logic clk_i,
    input logic rst_i,
    // pc
    pipeline_com.dst pc_i,
    // ibus
    bi_com.req ibus,
    // output
    pipeline_com.src fetch_packet_o
);

  core_frontend_pkg::pc_packet_t pc_packet;
  common::addr_t curr_pc;
  common::addr_t req_pc_q;
  common::addr_t active_req_pc;
  core_common_pkg::br_pred_info_t req_pred_info_q;
  core_common_pkg::br_pred_info_t active_req_pred_info;
  common::ibus_req_t ibus_req;
  common::u32 ibus_data;
  core_frontend_pkg::fetch_packet_t fetch_packet;
  core_common_pkg::br_packet_t ctrl_packet;
  logic can_update;
  logic req_valid_q;
  logic req_kill_q;
  logic flush;
  logic new_req;
  logic active_req_valid;
  logic active_req_killed;
  logic response_fire;

  assign pc_packet = core_frontend_pkg::pc_packet_t'(pc_i.data);
  assign ctrl_packet = core_common_pkg::br_packet_t'(fetch_packet_o.ctrl_data);
  assign flush = fetch_packet_o.ctrl && !ctrl_packet.pred_correct;
  assign curr_pc = pc_packet.pc;
  assign ibus_data = common::u32'(ibus.resp_data);
  assign ibus.req_data = ibus_req;

  assign can_update = !fetch_packet_o.valid || fetch_packet_o.consume;
  assign new_req = pc_i.valid && !req_valid_q && can_update && !flush;
  assign active_req_valid = req_valid_q || new_req;
  assign active_req_pc = req_valid_q ? req_pc_q : curr_pc;
  assign active_req_pred_info = req_valid_q ? req_pred_info_q : pc_packet.pred_info;
  assign active_req_killed = req_valid_q ? req_kill_q : 1'b0;
  assign response_fire = active_req_valid && ibus.done && can_update;
  assign pc_i.consume = response_fire && !active_req_killed && !flush;
  assign pc_i.ctrl = fetch_packet_o.ctrl;
  assign pc_i.ctrl_data = fetch_packet_o.ctrl_data;
  assign ibus.valid = active_req_valid;
  assign ibus_req = '{valid: active_req_valid, addr: active_req_pc};

  always_ff @(posedge clk_i) begin : output_driver
    if (rst_i || flush) begin
      fetch_packet_o.valid <= 1'b0;
    end else begin
      if (can_update) begin
        fetch_packet_o.valid <= response_fire && !active_req_killed;
        fetch_packet_o.data  <= fetch_packet;
      end
    end
  end

  always_ff @(posedge clk_i) begin : req_driver
    if (rst_i) begin
      req_valid_q <= 1'b0;
      req_kill_q  <= 1'b0;
      req_pc_q    <= '0;
      req_pred_info_q <= '0;
    end else begin
      if (flush && req_valid_q && !response_fire) begin
        req_kill_q <= 1'b1;
      end

      if (response_fire) begin
        req_valid_q <= 1'b0;
        req_kill_q  <= 1'b0;
        req_pc_q    <= '0;
        req_pred_info_q <= '0;
      end else if (new_req) begin
        req_valid_q <= 1'b1;
        req_kill_q  <= 1'b0;
        req_pc_q    <= curr_pc;
        req_pred_info_q <= pc_packet.pred_info;
      end
    end
  end

  always_comb begin : fetch_packet_driver
    fetch_packet = '{instr_word: ibus_data, pc: active_req_pc, pred_info: active_req_pred_info};
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("instr_fetch", $sformatf(
                           "rst_i=%0b ack=%0b valid=%0b curr_pc=%016h pred_target=%016h pc_ack=%0b ctrl=%0b flush=%0b req_valid=%0b req_kill=%0b new_req=%0b response_fire=%0b ibus_valid=%0b ibus_addr=%016h accept=%0b done=%0b data=%08h fetch_pc=%016h fetch_instr=%08h\n",
                           rst_i,
                           fetch_packet_o.consume,
                           fetch_packet_o.valid,
                           curr_pc,
                           pc_packet.pred_info.target,
                           pc_i.consume,
                           fetch_packet_o.ctrl,
                           flush,
                           req_valid_q,
                           req_kill_q,
                           new_req,
                           response_fire,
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
