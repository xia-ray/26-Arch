`ifndef BACKEND_FN_UNIT_LSU_SV
`define BACKEND_FN_UNIT_LSU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module lsu
  import core_backend_pkg::lsu_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
  import core_backend_pkg::bypass_emit_t;
  #(
    parameter int unsigned LsuIdx = 0
  )
(
    input logic clk, rst,
    lsq_lsu_reg.dst exec_packet_i,
    fu_completion_reg.src completion_packet_o,
    lsq_data_update.emit lsq_data_update_o,
    lsq_fwd.req lsq_fwd_o,
    dcache_rbus.req dcache_rreq_io,
    output logic bypass_valid_o,
    output bypass_emit_t bypass_o
);

  completion_packet_t completion_packet_d, completion_packet_q;
  lsu_exec_packet_t pending_load_packet_d, pending_load_packet_q;
  core_backend_pkg::lsq_idx_t data_entry_idx_d, data_entry_idx_q;
  common::word_t data_d, data_q;
  logic completion_valid_d, completion_valid_q;
  logic data_valid_d, data_valid_q;
  logic load_pending_d, load_pending_q;
  logic drop_load_d, drop_load_q;

`ifndef SYNTHESIS
  longint unsigned perf_busy_cycles;
`endif

  assign completion_packet_o.valid[LsuIdx] = completion_valid_q;
  assign completion_packet_o.completion_packet[LsuIdx] = completion_packet_q;
  assign lsq_data_update_o.valid[LsuIdx] = data_valid_q;
  assign lsq_data_update_o.entry_idx[LsuIdx] = data_entry_idx_q;
  assign lsq_data_update_o.data[LsuIdx] = data_q;

  always_comb begin
    lsu_exec_packet_t packet;
    common::addr_t addr;

    // default
    packet = exec_packet_i.exec_packet[LsuIdx];
    addr = packet.addr;
    exec_packet_i.ctrl[LsuIdx] = completion_packet_o.ctrl[LsuIdx];
    exec_packet_i.ctrl_data[LsuIdx] = completion_packet_o.ctrl_data[LsuIdx];
    lsq_fwd_o.addr[LsuIdx] = addr;
    lsq_fwd_o.size[LsuIdx] = packet.instr.size;
    lsq_fwd_o.idx[LsuIdx] = packet.lsq_idx;
    dcache_rreq_io.addr[LsuIdx] = addr;

    // normal dataflow

    // control overwrite
  end

  always_comb begin
    lsu_exec_packet_t packet;
    logic completion_ready;
    logic is_load;

    // default
    packet = exec_packet_i.exec_packet[LsuIdx];
    completion_ready = !completion_valid_q || completion_packet_o.consume[LsuIdx];
    is_load = packet.instr.ls_type == core_common_pkg::LS_LOAD;
    dcache_rreq_io.valid[LsuIdx] = 1'b0;

    // normal dataflow
    if (!load_pending_q && exec_packet_i.valid[LsuIdx] && completion_ready &&
        is_load && !lsq_fwd_o.valid[LsuIdx]) begin
      dcache_rreq_io.valid[LsuIdx] = 1'b1;
    end

    // control overwrite
  end

  always_comb begin
    lsu_exec_packet_t packet;
    logic completion_ready;
    logic data_ready;
    logic is_store;
    logic is_load;
    common::addr_t addr;

    // default
    completion_packet_d = completion_packet_q;
    completion_valid_d = completion_valid_q;
    pending_load_packet_d = pending_load_packet_q;
    load_pending_d = load_pending_q;
    drop_load_d = drop_load_q;
    data_entry_idx_d = data_entry_idx_q;
    data_d = data_q;
    data_valid_d = 1'b0;

    packet = exec_packet_i.exec_packet[LsuIdx];
    is_store = packet.instr.ls_type == core_common_pkg::LS_STORE;
    is_load = packet.instr.ls_type == core_common_pkg::LS_LOAD;
    addr = packet.addr;
    completion_ready = !completion_valid_q || completion_packet_o.consume[LsuIdx];
    data_ready = !data_valid_q;

    exec_packet_i.consume[LsuIdx] = 1'b0;
    dcache_rreq_io.ack[LsuIdx] = 1'b0;
    bypass_valid_o = 1'b0;
    bypass_o = '0;

    // normal dataflow
    if (completion_packet_o.consume[LsuIdx]) begin
      completion_valid_d = 1'b0;
    end

    if (load_pending_q && dcache_rreq_io.done[LsuIdx] && (completion_ready || drop_load_q)) begin
      if (!drop_load_q) begin
        completion_packet_d = get_completion_packet(
          pending_load_packet_q,
          format_load_data(pending_load_packet_q, dcache_rreq_io.data[LsuIdx])
        );
        completion_valid_d = 1'b1;
        bypass_valid_o = completion_packet_d.dst_reg.wen && completion_packet_d.dst_reg.rd != '0;
        bypass_o = get_bypass_packet(completion_packet_d);
      end
      load_pending_d = 1'b0;
      pending_load_packet_d = '0;
      drop_load_d = 1'b0;
      dcache_rreq_io.ack[LsuIdx] = 1'b1;
    end

    if (!load_pending_q && exec_packet_i.valid[LsuIdx] && completion_ready) begin
      if (is_store && data_ready) begin
        exec_packet_i.consume[LsuIdx] = 1'b1;
        completion_packet_d = get_completion_packet(packet, '0);
        completion_valid_d = 1'b1;
        data_entry_idx_d = packet.lsq_idx;
        data_d = packet.store_data;
        data_valid_d = 1'b1;
      end else if (is_load) begin
        if (lsq_fwd_o.valid[LsuIdx]) begin
          exec_packet_i.consume[LsuIdx] = 1'b1;
          completion_packet_d = get_completion_packet(
            packet,
            format_load_data(packet, lsq_fwd_o.data[LsuIdx])
          );
          completion_valid_d = 1'b1;
          bypass_valid_o = completion_packet_d.dst_reg.wen && completion_packet_d.dst_reg.rd != '0;
          bypass_o = get_bypass_packet(completion_packet_d);
        end else begin
          if (dcache_rreq_io.accept[LsuIdx]) begin
            exec_packet_i.consume[LsuIdx] = 1'b1;
            if (dcache_rreq_io.done[LsuIdx]) begin
              completion_packet_d = get_completion_packet(
                packet,
                format_load_data(packet, dcache_rreq_io.data[LsuIdx])
              );
              completion_valid_d = 1'b1;
              bypass_valid_o = completion_packet_d.dst_reg.wen && completion_packet_d.dst_reg.rd != '0;
              bypass_o = get_bypass_packet(completion_packet_d);
              dcache_rreq_io.ack[LsuIdx] = 1'b1;
            end else begin
              pending_load_packet_d = packet;
              load_pending_d = 1'b1;
              drop_load_d = 1'b0;
            end
          end
        end
      end
    end

    // control overwrite
    if (completion_packet_o.ctrl[LsuIdx] && completion_valid_d) begin
      if (is_flushed(completion_packet_o.ctrl[LsuIdx], completion_packet_o.ctrl_data[LsuIdx],
                     completion_packet_d.instr_mask)) begin
        completion_valid_d = 1'b0;
        data_valid_d = 1'b0;
      end else begin
        completion_packet_d =
            packet_after_ctrl(completion_packet_d, completion_packet_o.ctrl_data[LsuIdx]);
      end
    end
    if (completion_packet_o.ctrl[LsuIdx] && bypass_valid_o) begin
      if (is_flushed(completion_packet_o.ctrl[LsuIdx], completion_packet_o.ctrl_data[LsuIdx],
                     bypass_o.spec_mask)) begin
        bypass_valid_o = 1'b0;
        bypass_o = '0;
      end else begin
        bypass_o.spec_mask =
            core_backend_pkg::ctrl_apply_mask(completion_packet_o.ctrl_data[LsuIdx], bypass_o.spec_mask);
      end
    end

    if (completion_packet_o.ctrl[LsuIdx] && load_pending_d) begin
      if (is_flushed(completion_packet_o.ctrl[LsuIdx], completion_packet_o.ctrl_data[LsuIdx],
                     pending_load_packet_d.instr_mask)) begin
        drop_load_d = 1'b1;
      end else begin
        pending_load_packet_d =
            load_packet_after_ctrl(pending_load_packet_d, completion_packet_o.ctrl_data[LsuIdx]);
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      completion_packet_q <= '0;
      pending_load_packet_q <= '0;
      completion_valid_q <= 1'b0;
      load_pending_q <= 1'b0;
      drop_load_q <= 1'b0;
      data_entry_idx_q <= '0;
      data_q <= '0;
      data_valid_q <= 1'b0;
    end else begin
      completion_packet_q <= completion_packet_d;
      pending_load_packet_q <= pending_load_packet_d;
      completion_valid_q <= completion_valid_d;
      load_pending_q <= load_pending_d;
      drop_load_q <= drop_load_d;
      data_entry_idx_q <= data_entry_idx_d;
      data_q <= data_d;
      data_valid_q <= data_valid_d;
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_busy_cycles <= '0;
    end else begin
      perf_busy_cycles <= perf_busy_cycles +
          longint'(load_pending_q || completion_valid_q || data_valid_q);
    end
  end
`endif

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

  function automatic lsu_exec_packet_t load_packet_after_ctrl(
    input lsu_exec_packet_t packet,
    input core_backend_pkg::ctrl_data_t ctrl_data
  );
    lsu_exec_packet_t out;

    out = packet;
    out.instr_mask = core_backend_pkg::ctrl_apply_mask(ctrl_data, packet.instr_mask);
    return out;
  endfunction

  function automatic completion_packet_t get_completion_packet(
    input lsu_exec_packet_t packet,
    input common::word_t data
  );
    return '{
      dst_reg: packet.dst_reg,
      dst_data: data,
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic bypass_emit_t get_bypass_packet(input completion_packet_t packet);
    return '{data: packet.dst_data, rd: packet.dst_reg.rd, spec_mask: packet.instr_mask};
  endfunction

  function automatic common::word_t format_load_data(
    input lsu_exec_packet_t packet,
    input common::word_t data
  );
    common::word_t shifted_data;

    shifted_data = data >> (int'(packet.addr[2:0]) * 8);
    unique case (packet.instr.size)
      common::MSIZE1: begin
        return packet.instr.sgn ? {{56{shifted_data[7]}}, shifted_data[7:0]} :
                                  {56'b0, shifted_data[7:0]};
      end
      common::MSIZE2: begin
        return packet.instr.sgn ? {{48{shifted_data[15]}}, shifted_data[15:0]} :
                                  {48'b0, shifted_data[15:0]};
      end
      common::MSIZE4: begin
        return packet.instr.sgn ? {{32{shifted_data[31]}}, shifted_data[31:0]} :
                                  {32'b0, shifted_data[31:0]};
      end
      common::MSIZE8: begin
        return shifted_data;
      end
      default: begin
        return shifted_data;
      end
    endcase
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "busy_cycles=%0d busy=%0b in_valid=%0b in_consume=%0b load_pending=%0b out_valid=%0b fwd=%0b dcache=%0b accept=%0b done=%0b\n",
`ifndef SYNTHESIS
          perf_busy_cycles,
`else
          0,
`endif
          load_pending_q || completion_valid_q || data_valid_q,
          exec_packet_i.valid[LsuIdx],
          exec_packet_i.consume[LsuIdx],
          load_pending_q,
          completion_packet_o.valid[LsuIdx],
          lsq_fwd_o.valid[LsuIdx],
          dcache_rreq_io.valid[LsuIdx],
          dcache_rreq_io.accept[LsuIdx],
          dcache_rreq_io.done[LsuIdx]
        )
      );
      core_log_pkg::file_log(
        "lsu",
        $sformatf(
          "idx=%0d in_valid=%0b in_consume=%0b rob=%0d pending_rob=%0d load_pending=%0b load_pending_d=%0b complete_valid=%0b data_valid=%0b fwd_valid=%0b dcache_valid=%0b accept=%0b done=%0b addr=%016h\n",
          LsuIdx,
          exec_packet_i.valid[LsuIdx],
          exec_packet_i.consume[LsuIdx],
          exec_packet_i.exec_packet[LsuIdx].rob_idx,
          pending_load_packet_q.rob_idx,
          load_pending_q,
          load_pending_d,
          completion_valid_d,
          data_valid_d,
          lsq_fwd_o.valid[LsuIdx],
          dcache_rreq_io.valid[LsuIdx],
          dcache_rreq_io.accept[LsuIdx],
          dcache_rreq_io.done[LsuIdx],
          dcache_rreq_io.addr[LsuIdx]
        )
      );
    end
  end

endmodule

`endif
