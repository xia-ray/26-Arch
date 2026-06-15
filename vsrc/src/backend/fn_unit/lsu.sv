`ifndef BACKEND_FN_UNIT_LSU_SV
`define BACKEND_FN_UNIT_LSU_SV

`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"
`include "src/uni_com.sv"

// TODO: Add lsq data forwarding.
module lsu
  import core_common_pkg::LS_LOAD;
  import core_common_pkg::LS_STORE;
  import core_backend_pkg::lsu_exec_packet_t;
  import core_backend_pkg::lsq_sync_req_t;
  import core_backend_pkg::lsq_fwd_req_t;
  import core_backend_pkg::lsq_fwd_resp_t;
  import core_backend_pkg::mem_adapter_rreq_t;
  import core_backend_pkg::mem_adapter_rresp_t;
  import core_backend_pkg::completion_packet_t;
  import core_conf_pkg::LSQ_FORWARD_ENABLE;
(
    input logic clk_i,
    input logic rst_i,
    uni_com.dst pipeline_ctrl_i,
    uni_com.src pipeline_ctrl_o,
    // execution packet
    uni_com.dst exec_packet_i,
    // lsq
    uni_com.src lsq_sync_req_o,
    bi_com.req lsq_fwd_o,
    // load bus
    bi_com.req mem_read_o,
    // output
    uni_com.src completion_packet_o
);

  logic load_pending, load_mem_acked;
  lsu_exec_packet_t   exec_packet;
  lsu_exec_packet_t   exec_packet_ctrl;
  lsu_exec_packet_t   load_packet;
  lsq_sync_req_t      lsq_sync_req;
  lsq_fwd_req_t       lsq_fwd_req;
  lsq_fwd_resp_t      lsq_fwd_resp;
  mem_adapter_rreq_t  mem_rreq;
  mem_adapter_rresp_t mem_rresp;
  completion_packet_t completion_packet;
  core_backend_pkg::ctrl_t pipeline_ctrl;
  logic exec_flushed;
  logic load_flushed;
  logic completion_flushed;
  logic completion_ready;
  logic in_recover_q;
  logic load_fwd_hit;
  logic load_fwd_mem;
  logic exec_packet_ready;
  logic [63:0] load_cnt_q;
  logic [63:0] store_cnt_q;
  logic [63:0] load_fwd_cnt_q;
  logic [63:0] load_mem_cnt_q;
  logic [63:0] stall_cnt_q;

  assign exec_packet = lsu_exec_packet_t'(exec_packet_i.data);
  assign pipeline_ctrl = core_backend_pkg::ctrl_t'(pipeline_ctrl_i.data);
  assign exec_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, exec_packet.instr_mask);
  assign load_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, load_packet.instr_mask);
  assign completion_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, completion_packet.instr_mask);
  assign pipeline_ctrl_o.valid = pipeline_ctrl_i.valid;
  assign pipeline_ctrl_o.data = pipeline_ctrl;
  assign pipeline_ctrl_i.consume = pipeline_ctrl_o.consume;
  assign completion_ready = !completion_packet_o.valid || completion_packet_o.consume ||
      completion_flushed;
  assign exec_packet_ready = exec_flushed || exec_packet.instr.ls_type != LS_LOAD ||
      !LSQ_FORWARD_ENABLE || lsq_fwd_o.done;
  assign exec_packet_i.consume = exec_packet_i.valid && !in_recover_q &&
      !load_pending && completion_ready && exec_packet_ready;
  assign completion_packet_o.data = completion_packet;
  assign lsq_sync_req_o.data = lsq_sync_req;
  assign lsq_fwd_o.req_data = lsq_fwd_req;
  assign lsq_fwd_resp = lsq_fwd_resp_t'(lsq_fwd_o.resp_data);
  assign mem_read_o.req_data = mem_rreq;
  assign mem_rresp = mem_adapter_rresp_t'(mem_read_o.resp_data);
  assign load_fwd_hit = LSQ_FORWARD_ENABLE && lsq_fwd_o.done && lsq_fwd_resp.hit;
  assign load_fwd_mem = !LSQ_FORWARD_ENABLE || (lsq_fwd_o.done && !lsq_fwd_resp.hit);

  always_comb begin : exec_packet_ctrl_driver
    exec_packet_ctrl = exec_packet;
    if (pipeline_ctrl_i.valid) begin
      exec_packet_ctrl.instr_mask = core_backend_pkg::ctrl_apply_mask(
          pipeline_ctrl, exec_packet.instr_mask
      );
    end
  end

  always_comb begin : req_driver
    lsq_sync_req_o.valid = 1'b0;
    lsq_sync_req = '0;
    mem_read_o.valid = 1'b0;
    mem_rreq = '0;

    if (load_pending && !in_recover_q && !load_flushed) begin
      if (!load_mem_acked && load_fwd_mem) begin
        mem_read_o.valid = 1'b1;
        mem_rreq = rreq_from_packet(load_packet);
      end
      if (!load_mem_acked && load_fwd_hit && !load_flushed &&
          completion_ready) begin
        lsq_sync_req_o.valid = 1'b1;
        lsq_sync_req =
            lsq_sync_req_from_packet(load_packet, load_data(load_packet, lsq_fwd_resp.data));
      end
      if (mem_read_o.done && !load_flushed && completion_ready) begin
        lsq_sync_req_o.valid = 1'b1;
        lsq_sync_req = lsq_sync_req_from_packet(load_packet, load_data(load_packet, mem_rresp));
      end
    end else if (exec_packet_i.valid && exec_packet_i.consume && !exec_flushed) begin
      case (exec_packet.instr.ls_type)
        LS_STORE: begin
          lsq_sync_req_o.valid = 1'b1;
          lsq_sync_req = lsq_sync_req_from_packet(exec_packet_ctrl, store_data(exec_packet_ctrl));
        end
        LS_LOAD: begin
          if (load_fwd_mem) begin
            mem_read_o.valid = 1'b1;
            mem_rreq = rreq_from_packet(exec_packet_ctrl);
          end else if (load_fwd_hit) begin
            lsq_sync_req_o.valid = 1'b1;
            lsq_sync_req =
                lsq_sync_req_from_packet(exec_packet_ctrl,
                                         load_data(exec_packet_ctrl, lsq_fwd_resp.data));
          end
        end
        default: begin
        end
      endcase
    end
  end

  always_comb begin : forward_req_driver
    lsq_fwd_o.valid = 1'b0;
    lsq_fwd_req = '0;
    if (LSQ_FORWARD_ENABLE && load_pending && !load_mem_acked &&
        !in_recover_q && !load_flushed) begin
      lsq_fwd_o.valid = 1'b1;
      lsq_fwd_req = lsq_fwd_req_from_packet(load_packet);
    end else if (LSQ_FORWARD_ENABLE &&
                 completion_ready &&
                 exec_packet_i.valid &&
                 !exec_flushed &&
                 exec_packet.instr.ls_type == LS_LOAD) begin
      lsq_fwd_o.valid = 1'b1;
      lsq_fwd_req = lsq_fwd_req_from_packet(exec_packet);
    end
  end

  always_ff @(posedge clk_i) begin : lsu_driver
    if (rst_i) begin
      load_pending <= 1'b0;
      load_mem_acked <= 1'b0;
      load_packet <= '0;
      in_recover_q <= 1'b0;
      completion_packet_o.valid <= 1'b0;
      completion_packet <= '0;
      load_cnt_q <= '0;
      store_cnt_q <= '0;
      load_fwd_cnt_q <= '0;
      load_mem_cnt_q <= '0;
      stall_cnt_q <= '0;
    end else begin
      if (exec_packet_i.valid && !exec_packet_i.consume) begin
        stall_cnt_q <= stall_cnt_q + 64'd1;
      end

      if (pipeline_ctrl_i.valid && completion_flushed) begin
        completion_packet_o.valid <= 1'b0;
        completion_packet <= '0;
      end else if (completion_packet_o.valid && completion_packet_o.consume)
        completion_packet_o.valid <= 1'b0;

      if (in_recover_q) begin
        if (!load_mem_acked || mem_read_o.done) begin
          in_recover_q <= 1'b0;
          load_pending <= 1'b0;
          load_mem_acked <= 1'b0;
          load_packet <= '0;
        end
      end else if (load_flushed) begin
        in_recover_q <= load_pending && load_mem_acked && !mem_read_o.done;
        load_pending <= load_pending && load_mem_acked && !mem_read_o.done;
        load_mem_acked <= load_pending && load_mem_acked && !mem_read_o.done;
      end else if (pipeline_ctrl_i.valid) begin
        load_packet.instr_mask <= core_backend_pkg::ctrl_apply_mask(
            pipeline_ctrl, load_packet.instr_mask
        );
        completion_packet.instr_mask <= core_backend_pkg::ctrl_apply_mask(
            pipeline_ctrl, completion_packet.instr_mask
        );
      end

      if (!in_recover_q && load_pending && mem_read_o.done && !load_flushed &&
          completion_ready) begin
        load_pending <= 1'b0;
        load_mem_acked <= 1'b0;
        completion_packet_o.valid <= 1'b1;
        completion_packet <= completion_packet_load(load_packet, load_data(load_packet, mem_rresp));
      end else if (!in_recover_q && load_pending && !load_mem_acked &&
                   load_fwd_hit && !load_flushed && completion_ready) begin
        load_pending <= 1'b0;
        completion_packet_o.valid <= 1'b1;
        completion_packet <= completion_packet_load(
            load_packet, load_data(load_packet, lsq_fwd_resp.data)
        );
      end else if (!in_recover_q && load_pending && mem_read_o.accept && !load_flushed) begin
        load_mem_acked <= 1'b1;
      end else if (!in_recover_q && exec_packet_i.valid && exec_packet_i.consume &&
                   !exec_flushed) begin
        case (exec_packet.instr.ls_type)
          LS_STORE: begin
            store_cnt_q <= store_cnt_q + 64'd1;
            completion_packet_o.valid <= 1'b1;
            completion_packet <= completion_packet_store(exec_packet_ctrl);
          end
          LS_LOAD: begin
            load_cnt_q <= load_cnt_q + 64'd1;
            if (load_fwd_hit) begin
              load_fwd_cnt_q <= load_fwd_cnt_q + 64'd1;
              completion_packet_o.valid <= 1'b1;
              completion_packet <= completion_packet_load(
                  exec_packet_ctrl, load_data(exec_packet_ctrl, lsq_fwd_resp.data)
              );
            end else begin
              load_mem_cnt_q <= load_mem_cnt_q + 64'd1;
              load_pending <= 1'b1;
              load_mem_acked <= mem_read_o.accept;
              load_packet <= exec_packet_ctrl;
            end
          end
          default: begin
          end
        endcase
      end
    end
  end

  function automatic mem_adapter_rreq_t rreq_from_packet(input lsu_exec_packet_t packet);
    return '{size: packet.instr.size, addr: packet.src_data.data1 + packet.src_data.imm};
  endfunction

  function automatic lsq_fwd_req_t lsq_fwd_req_from_packet(input lsu_exec_packet_t packet);
    return
    '{
        addr: packet.src_data.data1 + packet.src_data.imm,
        size: packet.instr.size,
        idx: packet.lsq_idx
    }
    ;
  endfunction

  function automatic lsq_sync_req_t lsq_sync_req_from_packet(input lsu_exec_packet_t packet,
                                                             input common::word_t data);
    return
    '{
        entry_idx: packet.lsq_idx,
        addr: packet.src_data.data1 + packet.src_data.imm,
        strobe: store_strobe(packet),
        data: data,
        addr_sync: 1'b1,
        data_sync: 1'b1
    }
    ;
  endfunction

  function automatic logic [2:0] byte_offset(input lsu_exec_packet_t packet);
    common::addr_t addr;
    addr = packet.src_data.data1 + packet.src_data.imm;
    return addr[2:0];
  endfunction

  function automatic common::strobe_t size_strobe(input common::msize_t size);
    case (size)
      common::MSIZE1: return 8'h01;
      common::MSIZE2: return 8'h03;
      common::MSIZE4: return 8'h0f;
      common::MSIZE8: return 8'hff;
      default: return '0;
    endcase
  endfunction

  function automatic common::strobe_t store_strobe(input lsu_exec_packet_t packet);
    return size_strobe(packet.instr.size) << byte_offset(packet);
  endfunction

  function automatic common::word_t store_data(input lsu_exec_packet_t packet);
    return packet.src_data.data2 << {byte_offset(packet), 3'b000};
  endfunction

  function automatic common::word_t load_data(input lsu_exec_packet_t packet,
                                              input common::word_t bus_data);
    common::word_t shifted_data;
    shifted_data = bus_data >> {byte_offset(packet), 3'b000};
    case (packet.instr.size)
      common::MSIZE1:
      return packet.instr.sgn ?
        {{56{shifted_data[7]}}, shifted_data[7:0]} :
        {56'b0, shifted_data[7:0]};
      common::MSIZE2:
      return packet.instr.sgn ?
        {{48{shifted_data[15]}}, shifted_data[15:0]} :
        {48'b0, shifted_data[15:0]};
      common::MSIZE4:
      return packet.instr.sgn ?
        {{32{shifted_data[31]}}, shifted_data[31:0]} :
        {32'b0, shifted_data[31:0]};
      common::MSIZE8: return shifted_data;
      default: return '0;
    endcase
  endfunction

  function automatic completion_packet_t completion_packet_store(input lsu_exec_packet_t packet);
    return
    '{
        dst_reg: packet.dst_reg,
        dst_data: '0,
        reorder_buffer_idx: packet.reorder_buffer_idx,
        instr_mask: packet.instr_mask
    }
    ;
  endfunction

  function automatic completion_packet_t completion_packet_load(input lsu_exec_packet_t packet,
                                                                input common::word_t data);
    return
    '{
        dst_reg: packet.dst_reg,
        dst_data: data,
        reorder_buffer_idx: packet.reorder_buffer_idx,
        instr_mask: packet.instr_mask
    }
    ;
  endfunction

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("lsu", $sformatf(
                           "rst=%0b valid=%0b ack=%0b load_pending=%0b load_acked=%0b recover=%0b ready=%0b cp_ack=%0b rob=%0d lsq=%0d instr_mask=%0h exec_ready=%0b load_rob=%0d load_lsq=%0d load_mask=%0h rvalid=%0b raccept=%0b rdone=%0b rdata=%016h fwd_valid=%0b fwd_done=%0b sync_valid=%0b completion_valid=%0b completion_rob=%0d completion_data=%016h completion_mask=%0h ctrl_valid=%0b ctrl_consume=%0b ctrl_type=%0d ctrl_mask=%0h exec_flushed=%0b load_flushed=%0b completion_flushed=%0b\n",
                           rst_i,
                           exec_packet_i.valid,
                           exec_packet_i.consume,
                           load_pending,
                           load_mem_acked,
                           in_recover_q,
                           completion_packet_o.valid,
                           completion_packet_o.consume,
                           exec_packet.reorder_buffer_idx,
                           exec_packet.lsq_idx,
                           exec_packet.instr_mask,
                           exec_packet_ready,
                           load_packet.reorder_buffer_idx,
                           load_packet.lsq_idx,
                           load_packet.instr_mask,
                           mem_read_o.valid,
                           mem_read_o.accept,
                           mem_read_o.done,
                           mem_rresp,
                           lsq_fwd_o.valid,
                           lsq_fwd_o.done,
                           lsq_sync_req_o.valid,
                           completion_packet_o.valid,
                           completion_packet.reorder_buffer_idx,
                           completion_packet.dst_data,
                           completion_packet.instr_mask,
                           pipeline_ctrl_i.valid,
                           pipeline_ctrl_i.consume,
                           pipeline_ctrl.ctrl_type,
                           pipeline_ctrl.spec_mask,
                           exec_flushed,
                           load_flushed,
                           completion_flushed
                           ));
    core_log_pkg::perf_log("lsu", $sformatf(
                           "load=%0d store=%0d load_fwd=%0d load_mem=%0d stall=%0d exec_valid=%0b exec_consume=%0b pending=%0b acked=%0b recover=%0b mem_valid=%0b mem_accept=%0b mem_done=%0b completion_valid=%0b\n",
                           load_cnt_q,
                           store_cnt_q,
                           load_fwd_cnt_q,
                           load_mem_cnt_q,
                           stall_cnt_q,
                           exec_packet_i.valid,
                           exec_packet_i.consume,
                           load_pending,
                           load_mem_acked,
                           in_recover_q,
                           mem_read_o.valid,
                           mem_read_o.accept,
                           mem_read_o.done,
                           completion_packet_o.valid
                           ));
  end

endmodule

`endif
