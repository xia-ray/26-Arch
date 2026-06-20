`ifndef BACKEND_FN_UNIT_LSU_SV
`define BACKEND_FN_UNIT_LSU_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/interface.sv"

module lsu
  import core_backend_pkg::lsu_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
(
    input logic clk, rst,
    iq_lsu_reg.dst exec_packet_i,
    fu_completion_reg.src completion_packet_o,
    lsq_data_update.emit lsq_data_update_o,
    lsq_fwd.req lsq_fwd_o,
    dcache_rbus.req dcache_rreq_io
);

  completion_packet_t completion_packet_d, completion_packet_q;
  core_backend_pkg::lsq_idx_t data_entry_idx_d, data_entry_idx_q;
  common::word_t data_d, data_q;
  logic completion_valid_d, completion_valid_q;
  logic data_valid_d, data_valid_q;

  assign completion_packet_o.valid = completion_valid_q;
  assign completion_packet_o.completion_packet = completion_packet_q;
  assign lsq_data_update_o.valid = data_valid_q;
  assign lsq_data_update_o.entry_idx = data_entry_idx_q;
  assign lsq_data_update_o.data = data_q;

  always_comb begin
    lsu_exec_packet_t packet;
    logic completion_ready;
    logic data_ready;
    logic is_store;

    // default
    completion_packet_d = completion_packet_q;
    completion_valid_d = completion_valid_q;
    data_entry_idx_d = data_entry_idx_q;
    data_d = data_q;
    data_valid_d = 1'b0;

    packet = exec_packet_i.exec_packet;
    is_store = packet.instr.ls_type == core_common_pkg::LS_STORE;
    completion_ready = !completion_valid_q || completion_packet_o.consume;
    data_ready = !data_valid_q;

    exec_packet_i.consume = exec_packet_i.valid && completion_ready && (!is_store || data_ready);
    exec_packet_i.ctrl = completion_packet_o.ctrl;
    exec_packet_i.ctrl_data = completion_packet_o.ctrl_data;

    lsq_fwd_o.addr = '0;
    lsq_fwd_o.size = packet.instr.size;
    lsq_fwd_o.idx = packet.lsq_idx;

    dcache_rreq_io.valid = 1'b0;
    dcache_rreq_io.addr = '0;
    dcache_rreq_io.ack = 1'b0;

    // normal dataflow
    if (completion_packet_o.consume) begin
      completion_valid_d = 1'b0;
    end

    if (exec_packet_i.valid && exec_packet_i.consume) begin
      completion_packet_d = get_completion_packet(packet);
      completion_valid_d = 1'b1;
      if (is_store) begin
        data_entry_idx_d = packet.lsq_idx;
        data_d = packet.src_data.data2;
        data_valid_d = 1'b1;
      end
    end

    // control overwrite
    if (completion_packet_o.ctrl && completion_valid_d) begin
      if (is_flushed(completion_packet_o.ctrl, completion_packet_o.ctrl_data,
                     completion_packet_d.instr_mask)) begin
        completion_valid_d = 1'b0;
        data_valid_d = 1'b0;
      end else begin
        completion_packet_d = packet_after_ctrl(completion_packet_d, completion_packet_o.ctrl_data);
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      completion_packet_q <= '0;
      completion_valid_q <= 1'b0;
      data_entry_idx_q <= '0;
      data_q <= '0;
      data_valid_q <= 1'b0;
    end else begin
      completion_packet_q <= completion_packet_d;
      completion_valid_q <= completion_valid_d;
      data_entry_idx_q <= data_entry_idx_d;
      data_q <= data_d;
      data_valid_q <= data_valid_d;
    end
  end

  function automatic logic is_flushed(
    input logic ctrl,
    input core_backend_pkg::ctrl_data_t ctrl_data,
    input core_backend_pkg::spec_mask_t instr_mask
  );
    return ctrl && core_backend_pkg::ctrl_flush_packet(ctrl_data, instr_mask);
  endfunction

  function automatic completion_packet_t packet_after_ctrl(
    input completion_packet_t packet,
    input core_backend_pkg::ctrl_data_t ctrl_data
  );
    completion_packet_t out;

    out = packet;
    out.instr_mask = core_backend_pkg::ctrl_apply_mask(ctrl_data, packet.instr_mask);
    return out;
  endfunction

  function automatic completion_packet_t get_completion_packet(input lsu_exec_packet_t packet);
    return '{
      dst_reg: packet.dst_reg,
      dst_data: '0,
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

endmodule

`endif
