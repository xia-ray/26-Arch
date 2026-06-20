`ifndef BACKEND_LOAD_STORE_QUEUE_SV
`define BACKEND_LOAD_STORE_QUEUE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/interface.sv"

module load_store_queue
  import core_conf_pkg::LSQ_SIZE;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::lsq_entry_t;
(
    input logic clk, rst,
    // dispatch
    lsq_dispatch.resp dispatch_i,
    output core_backend_pkg::lsq_ptr_t tail_ptr,
    // for issue queue select
    output core_backend_pkg::lsq_issue_status_t issue_status_o[LSQ_SIZE],
    // from addr_gen
    lsq_addr_update.receive addr_update_i,
    // from lsu
    lsq_data_update.receive data_update_i[LSU_CNT - 1 : 0],
    // to lsu
    lsq_fwd.resp fwd_i[LSU_CNT - 1 : 0],
    // commit
    lsq_cmt.resp cmt_resp_io,
    // recover
    lsq_recover.receive recover_i
);

  lsq_entry_t entries_d[LSQ_SIZE];
  lsq_entry_t entries_q[LSQ_SIZE];
  core_backend_pkg::lsq_ptr_t head_ptr_d, head_ptr_q;
  core_backend_pkg::lsq_ptr_t tail_ptr_d, tail_ptr_q;

  assign dispatch_i.free_cnt = core_backend_pkg::lsq_size_t'(LSQ_SIZE) -
      get_count(head_ptr_q, tail_ptr_q);
  assign dispatch_i.next_idx = tail_ptr_q[core_conf_pkg::LSQ_LOG_SIZE - 1 : 0];
  assign tail_ptr = tail_ptr_q;

  always_comb begin
    core_backend_pkg::lsq_size_t count;

    // default
    entries_d = entries_q;
    head_ptr_d = head_ptr_q;
    tail_ptr_d = tail_ptr_q;
    count = get_count(head_ptr_q, tail_ptr_q);

    for (int i = 0; i < LSQ_SIZE; i++) begin
      issue_status_o[i] = '0;
    end
    cmt_resp_io.valid_cnt = '0;
    cmt_resp_io.entries = '{default: '0};
    for (int i = 0; i < LSU_CNT; i++) begin
      fwd_i[i].valid = 1'b0;
      fwd_i[i].data = '0;
    end

    // normal dataflow
    for (int i = 0; i < LSQ_SIZE; i++) begin
      issue_status_o[i] = '{
        addr_ready: entries_q[i].addr_valid,
        possible_hazard: get_possible_hazard(entries_q, i)
      };
    end

    cmt_resp_io.valid_cnt = get_head_cnt(count);
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_backend_pkg::lsq_size_t'(i) < count) begin
        cmt_resp_io.entries[i] =
            entries_q[head_ptr_q[core_conf_pkg::LSQ_LOG_SIZE - 1 : 0] + core_backend_pkg::lsq_idx_t'(i)];
      end
    end

    for (int i = 0; i < LSU_CNT; i++) begin
      fwd_i[i].valid = get_forward_valid(entries_q, fwd_i[i].idx, fwd_i[i].addr, fwd_i[i].size);
      fwd_i[i].data = get_forward_data(entries_q, fwd_i[i].idx, fwd_i[i].addr, fwd_i[i].size);
    end

    if (addr_update_i.valid) begin
      entries_d[addr_update_i.entry_idx].addr = addr_update_i.addr;
      entries_d[addr_update_i.entry_idx].addr_valid = 1'b1;
      entries_d[addr_update_i.entry_idx].strobe =
          get_strobe(entries_q[addr_update_i.entry_idx].size, addr_update_i.addr);
    end

    for (int i = 0; i < LSU_CNT; i++) begin
      if (data_update_i[i].valid) begin
        entries_d[data_update_i[i].entry_idx].data = data_update_i[i].data;
        entries_d[data_update_i[i].entry_idx].data_valid = 1'b1;
      end
    end

    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (dispatch_i.valid[i]) begin
        entries_d[tail_ptr_d[core_conf_pkg::LSQ_LOG_SIZE - 1 : 0]] =
            make_entry(dispatch_i.instr_packet[i]);
        tail_ptr_d++;
      end
    end

    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < cmt_resp_io.cmt_cnt &&
          get_count(head_ptr_d, tail_ptr_d) != '0) begin
        entries_d[head_ptr_d[core_conf_pkg::LSQ_LOG_SIZE - 1 : 0]] = '0;
        head_ptr_d++;
      end
    end

    // control overwrite
    if (recover_i.valid) begin
      tail_ptr_d = recover_i.lsq_tail;
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      entries_q <= '{default: '0};
      head_ptr_q <= '0;
      tail_ptr_q <= '0;
    end else begin
      entries_q <= entries_d;
      head_ptr_q <= head_ptr_d;
      tail_ptr_q <= tail_ptr_d;
    end
  end

  function automatic core_backend_pkg::lsq_size_t get_count(
    input core_backend_pkg::lsq_ptr_t head_ptr,
    input core_backend_pkg::lsq_ptr_t tail_ptr
  );
    return core_backend_pkg::lsq_size_t'(tail_ptr - head_ptr);
  endfunction

  function automatic lsq_entry_t make_entry(input core_common_pkg::instr_packet_t instr_packet);
    return '{
      ls_type: instr_packet.generic_instr.instr.ls_instr.ls_type,
      size: instr_packet.generic_instr.instr.ls_instr.size,
      strobe: '0,
      addr_valid: 1'b0,
      data_valid: instr_packet.generic_instr.instr.ls_instr.ls_type == core_common_pkg::LS_LOAD,
      addr: '0,
      data: '0,
      rob_idx: '0
    };
  endfunction

  function automatic core_common_pkg::issue_size_t get_head_cnt(
    input core_backend_pkg::lsq_size_t count
  );
    return count < core_conf_pkg::ISSUE_WIDTH ?
        core_common_pkg::issue_size_t'(count) :
        core_common_pkg::issue_size_t'(core_conf_pkg::ISSUE_WIDTH);
  endfunction

  function automatic common::strobe_t get_strobe(
    input common::msize_t size,
    input common::addr_t addr
  );
    common::strobe_t base;

    unique case (size)
      common::MSIZE1: base = 8'h01;
      common::MSIZE2: base = 8'h03;
      common::MSIZE4: base = 8'h0f;
      common::MSIZE8: base = 8'hff;
      default: base = '0;
    endcase
    return base << addr[2:0];
  endfunction

  function automatic logic get_possible_hazard(
    input lsq_entry_t entries[LSQ_SIZE],
    input int idx
  );
    for (int i = 0; i < LSQ_SIZE; i++) begin
      if (entries[i].ls_type == core_common_pkg::LS_STORE && !entries[i].addr_valid &&
          core_backend_pkg::lsq_idx_t'(i) < core_backend_pkg::lsq_idx_t'(idx)) begin
        return 1'b1;
      end
    end
    return 1'b0;
  endfunction

  function automatic logic get_forward_valid(
    input lsq_entry_t entries[LSQ_SIZE],
    input core_backend_pkg::lsq_idx_t idx,
    input common::addr_t addr,
    input common::msize_t size
  );
    `UNUSED_OK(size);
    for (int i = 0; i < LSQ_SIZE; i++) begin
      if (core_backend_pkg::lsq_idx_t'(i) < idx &&
          entries[i].ls_type == core_common_pkg::LS_STORE &&
          entries[i].addr_valid &&
          entries[i].data_valid &&
          entries[i].addr == addr) begin
        return 1'b1;
      end
    end
    return 1'b0;
  endfunction

  function automatic common::word_t get_forward_data(
    input lsq_entry_t entries[LSQ_SIZE],
    input core_backend_pkg::lsq_idx_t idx,
    input common::addr_t addr,
    input common::msize_t size
  );
    `UNUSED_OK(size);
    for (int i = 0; i < LSQ_SIZE; i++) begin
      if (core_backend_pkg::lsq_idx_t'(i) < idx &&
          entries[i].ls_type == core_common_pkg::LS_STORE &&
          entries[i].addr_valid &&
          entries[i].data_valid &&
          entries[i].addr == addr) begin
        return entries[i].data;
      end
    end
    return '0;
  endfunction

endmodule

`endif
