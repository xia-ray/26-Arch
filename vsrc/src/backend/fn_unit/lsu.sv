`ifndef __BACKEND_FN_UNIT_LSU_SV
`define __BACKEND_FN_UNIT_LSU_SV

`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_log_pkg.sv"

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
  input logic clk, rst,
  // execution packet
  input logic valid,
  input lsu_exec_packet_t exec_packet,
  output logic ack,
  // lsq
  output lsq_sync_req_t lsq_sync_req,
  output lsq_fwd_req_t lsq_fwd_req,
  input lsq_fwd_resp_t lsq_fwd_resp,
  // load bus
  output mem_adapter_rreq_t rreq,
  input mem_adapter_rresp_t rresp,
  // output
  input logic completion_packet_ack,
  output logic ready,
  output completion_packet_t completion_packet
);

logic load_pending, load_mem_acked;
lsu_exec_packet_t load_packet;
logic completion_valid;
completion_packet_t completion_packet_reg;

assign ack = !load_pending && !completion_valid;
assign ready = completion_valid;
assign completion_packet = completion_packet_reg;

always_comb begin : req_driver
  lsq_sync_req = '0;
  rreq = '0;

  if (load_pending) begin
    if (!load_mem_acked)
      rreq = rreq_from_packet(load_packet);
    if (LSQ_FORWARD_ENABLE && !load_mem_acked && lsq_fwd_resp.valid)
      lsq_sync_req = lsq_sync_req_from_packet(
        load_packet,
        load_data(load_packet, lsq_fwd_resp.data)
      );
    if (rresp.done)
      lsq_sync_req = lsq_sync_req_from_packet(
        load_packet,
        load_data(load_packet, rresp.data)
      );
  end else if (valid && ack) begin
    case (exec_packet.instr.ls_type)
      LS_STORE:
        lsq_sync_req = lsq_sync_req_from_packet(exec_packet, store_data(exec_packet));
      LS_LOAD: begin
        if (!LSQ_FORWARD_ENABLE || !lsq_fwd_resp.valid)
          rreq = rreq_from_packet(exec_packet);
        else
          lsq_sync_req = lsq_sync_req_from_packet(
            exec_packet,
            load_data(exec_packet, lsq_fwd_resp.data)
          );
      end
      default: begin end
    endcase
  end
end

always_comb begin : forward_req_driver
  lsq_fwd_req = '0;
  if (LSQ_FORWARD_ENABLE && load_pending && !load_mem_acked)
    lsq_fwd_req = lsq_fwd_req_from_packet(load_packet);
  else if (LSQ_FORWARD_ENABLE &&
           !completion_valid &&
           valid &&
           exec_packet.instr.ls_type == LS_LOAD)
    lsq_fwd_req = lsq_fwd_req_from_packet(exec_packet);
end

always_ff @(posedge clk) begin : lsu_driver
  if (rst) begin
    load_pending <= 1'b0;
    load_mem_acked <= 1'b0;
    load_packet <= '0;
    completion_valid <= 1'b0;
    completion_packet_reg <= '0;
  end else begin
    if (completion_valid && completion_packet_ack)
      completion_valid <= 1'b0;

    if (load_pending && rresp.done) begin
      load_pending <= 1'b0;
      load_mem_acked <= 1'b0;
      completion_valid <= 1'b1;
      completion_packet_reg <= completion_packet_load(
        load_packet,
        load_data(load_packet, rresp.data)
      );
    end else if (LSQ_FORWARD_ENABLE &&
                 load_pending &&
                 !load_mem_acked &&
                 lsq_fwd_resp.valid) begin
      load_pending <= 1'b0;
      completion_valid <= 1'b1;
      completion_packet_reg <= completion_packet_load(
        load_packet,
        load_data(load_packet, lsq_fwd_resp.data)
      );
    end else if (load_pending && rresp.ack) begin
      load_mem_acked <= 1'b1;
    end else if (valid && ack) begin
      case (exec_packet.instr.ls_type)
        LS_STORE: begin
          completion_valid <= 1'b1;
          completion_packet_reg <= completion_packet_store(exec_packet);
        end
        LS_LOAD: begin
          if (LSQ_FORWARD_ENABLE && lsq_fwd_resp.valid) begin
            completion_valid <= 1'b1;
            completion_packet_reg <= completion_packet_load(
              exec_packet,
              load_data(exec_packet, lsq_fwd_resp.data)
            );
          end else begin
            load_pending <= 1'b1;
            load_mem_acked <= rresp.ack;
            load_packet <= exec_packet;
          end
        end
        default: begin end
      endcase
    end
  end
end

function automatic mem_adapter_rreq_t rreq_from_packet(
  input lsu_exec_packet_t packet
);
  return '{
    valid: 1'b1,
    size: packet.instr.size,
    addr: packet.src_data.data1 + packet.src_data.imm
  };
endfunction

function automatic lsq_fwd_req_t lsq_fwd_req_from_packet(
  input lsu_exec_packet_t packet
);
  return '{
    addr: packet.src_data.data1 + packet.src_data.imm,
    size: packet.instr.size,
    idx: packet.lsq_idx
  };
endfunction

function automatic lsq_sync_req_t lsq_sync_req_from_packet(
  input lsu_exec_packet_t packet,
  input common::word_t data
);
  return '{
    valid: 1'b1,
    entry_idx: packet.lsq_idx,
    addr: packet.src_data.data1 + packet.src_data.imm,
    strobe: store_strobe(packet),
    data: data
  };
endfunction

function automatic logic[2:0] byte_offset(input lsu_exec_packet_t packet);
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

function automatic common::word_t load_data(
  input lsu_exec_packet_t packet,
  input common::word_t bus_data
);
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
    common::MSIZE8:
      return shifted_data;
    default:
      return '0;
  endcase
endfunction

function automatic completion_packet_t completion_packet_store(
  input lsu_exec_packet_t packet
);
  return '{
    dst_reg: packet.dst_reg,
    dst_data: '0,
    reorder_buffer_idx: packet.reorder_buffer_idx
  };
endfunction

function automatic completion_packet_t completion_packet_load(
  input lsu_exec_packet_t packet,
  input common::word_t data
);
  return '{
    dst_reg: packet.dst_reg,
    dst_data: data,
    reorder_buffer_idx: packet.reorder_buffer_idx
  };
endfunction

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("lsu", $sformatf(
    "rst=%0b valid=%0b ack=%0b load_pending=%0b ready=%0b cp_ack=%0b rob=%0d lsq=%0d rvalid=%0b rdone=%0b rdata=%016h completion_rob=%0d completion_data=%016h\n",
    rst, valid, ack, load_pending, ready, completion_packet_ack,
    exec_packet.reorder_buffer_idx, exec_packet.lsq_idx, rreq.valid,
    rresp.done, rresp.data, completion_packet.reorder_buffer_idx,
    completion_packet.dst_data));
end

endmodule

`endif
