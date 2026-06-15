`ifndef BACKEND_ADDR_GEN_SV
`define BACKEND_ADDR_GEN_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

module addr_gen
  import core_conf_pkg::ISSUE_QUEUE_LOG_SIZE;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::LSQ_SIZE;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_queue_entry_t;
  import core_backend_pkg::lsq_sync_req_t;
  import core_backend_pkg::lsq_issue_status_t;
  import core_backend_pkg::preg_rreq_t;
  import core_backend_pkg::preg_rresp_t;
(
    input logic clk_i,
    input logic rst_i,
    sig_com.dst entries_i,
    sig_com.dst lsq_status_i,
    sig_com.dst reorder_buffer_head_i,
    bi_com.req preg_read_o,
    uni_com.src lsq_sync_req_o
);

  issue_queue_entry_t entries[ISSUE_QUEUE_SIZE - 1 : 0];
  lsq_issue_status_t [LSQ_SIZE - 1 : 0] lsq_status;
  core_backend_pkg::reorder_buffer_idx_t reorder_buffer_head;
  core_backend_pkg::issue_queue_order_t entry_order[ISSUE_QUEUE_SIZE - 1 : 0];
  core_backend_pkg::issue_queue_order_t candidate_order;
  logic [ISSUE_QUEUE_LOG_SIZE - 1 : 0] candidate_entry;
  logic candidate_valid;
  logic read_fire;
  issue_packet_t selected_packet;
  issue_packet_t read_packet_q;
  logic read_pending_q;
  logic sync_valid_q;
  preg_rreq_t preg_rreq;
  preg_rresp_t preg_rresp;
  lsq_sync_req_t lsq_sync_req_q;

  assign reorder_buffer_head = core_backend_pkg::reorder_buffer_idx_t'(reorder_buffer_head_i.data);
  assign lsq_status = lsq_status_i.data;
  assign preg_rresp = preg_rresp_t'(preg_read_o.resp_data);
  assign preg_read_o.valid = read_fire;
  assign preg_read_o.req_data = preg_rreq;
  assign lsq_sync_req_o.valid = sync_valid_q;
  assign lsq_sync_req_o.data = lsq_sync_req_q;

  for (genvar i = 0; i < ISSUE_QUEUE_SIZE; i++) begin : gen_entries_com
    assign entries[i] = entries_i.data[i];
  end

  always_comb begin : order_driver
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++)
    entry_order[i] = entries[i].packet.reorder_buffer_idx - reorder_buffer_head;
  end

  always_comb begin : select_driver
    candidate_valid = 1'b0;
    candidate_entry = '0;
    candidate_order = '0;
    selected_packet = '0;

    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (entries[i].valid &&
          entries[i].packet.instr.instr_type == core_common_pkg::INSTR_LS &&
          entries[i].packet.rs1_ready &&
          !lsq_status[entries[i].packet.lsq_idx].addr_ready) begin
        if (!candidate_valid || entry_order[i] < candidate_order) begin
          candidate_valid = 1'b1;
          candidate_entry = i[ISSUE_QUEUE_LOG_SIZE-1 : 0];
          candidate_order = entry_order[i];
        end
      end
    end

    if (candidate_valid) selected_packet = entries[candidate_entry].packet;
  end

  always_comb begin : preg_req_driver
    read_fire = candidate_valid && !read_pending_q && !sync_valid_q;
    preg_rreq = '{
        rs1: selected_packet.reg_path.src.rs1,
        rs2: selected_packet.reg_path.src.rs2
    };
  end

  always_ff @(posedge clk_i) begin : addr_gen_driver
    if (rst_i) begin
      read_pending_q <= 1'b0;
      read_packet_q <= '0;
      sync_valid_q <= 1'b0;
      lsq_sync_req_q <= '0;
    end else begin
      if (sync_valid_q && lsq_sync_req_o.consume) begin
        sync_valid_q <= 1'b0;
        lsq_sync_req_q <= '0;
      end

      if (read_pending_q) begin
        read_pending_q <= 1'b0;
        sync_valid_q <= 1'b1;
        lsq_sync_req_q <= sync_req_from_packet(read_packet_q, preg_rresp);
      end else if (read_fire && preg_read_o.accept) begin
        read_pending_q <= 1'b1;
        read_packet_q <= selected_packet;
      end
    end
  end

  function automatic common::addr_t eff_addr(input issue_packet_t packet,
                                             input preg_rresp_t resp);
    return resp.data1 + packet.reg_path.src.imm;
  endfunction

  function automatic logic [2:0] byte_offset(input issue_packet_t packet,
                                             input preg_rresp_t resp);
    common::addr_t addr;
    addr = eff_addr(packet, resp);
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

  function automatic common::strobe_t store_strobe(input issue_packet_t packet,
                                                   input preg_rresp_t resp);
    return size_strobe(packet.instr.instr.ls_instr.size) << byte_offset(packet, resp);
  endfunction

  function automatic common::word_t store_data(input issue_packet_t packet,
                                               input preg_rresp_t resp);
    common::word_t src_data;
    src_data = packet.reg_path.src.use_rs2 ? resp.data2 : packet.reg_path.src.imm;
    return src_data << {byte_offset(packet, resp), 3'b000};
  endfunction

  function automatic lsq_sync_req_t sync_req_from_packet(input issue_packet_t packet,
                                                         input preg_rresp_t resp);
    return '{
        entry_idx: packet.lsq_idx,
        addr: eff_addr(packet, resp),
        strobe: store_strobe(packet, resp),
        data: store_data(packet, resp),
        addr_sync: 1'b1,
        data_sync: packet.instr.instr.ls_instr.ls_type == core_common_pkg::LS_STORE &&
            (!packet.reg_path.src.use_rs2 || packet.rs2_ready)
    };
  endfunction

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("addr_gen", $sformatf(
                           "rst=%0b cand_valid=%0b cand_entry=%0d read_fire=%0b read_pending=%0b sync_valid=%0b sync_consume=%0b read_rob=%0d read_lsq=%0d sync_addr=%016h sync_strobe=%02h sync_data=%016h addr_sync=%0b data_sync=%0b\n",
                           rst_i,
                           candidate_valid,
                           candidate_entry,
                           read_fire,
                           read_pending_q,
                           sync_valid_q,
                           lsq_sync_req_o.consume,
                           read_packet_q.reorder_buffer_idx,
                           read_packet_q.lsq_idx,
                           lsq_sync_req_q.addr,
                           lsq_sync_req_q.strobe,
                           lsq_sync_req_q.data,
                           lsq_sync_req_q.addr_sync,
                           lsq_sync_req_q.data_sync
                           ));
  end

endmodule

`endif
