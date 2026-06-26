`ifndef BACKEND_LOAD_STORE_QUEUE_SV
`define BACKEND_LOAD_STORE_QUEUE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module load_store_queue
  import core_conf_pkg::LSQ_SIZE;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::lsq_entry_t;
(
    input logic clk, rst,
    // dispatch
    lsq_dispatch.resp dispatch_i,
    // from addr_gen
    lsq_addr_update.receive addr_update_i,
    // from lsu
    lsq_data_update.receive data_update_i,
    // to lsu
    lsq_lsu_reg.src lsu_packet_o,
    lsq_fwd.resp fwd_i,
    // commit
    lsq_cmt.resp cmt_resp_io,
    pipeline_ctrl.receive pipeline_ctrl_i,
    // recover
    output core_backend_pkg::lsq_ptr_t tail_ptr,
    lsq_recover.receive recover_i
);

  lsq_entry_t entries_d[LSQ_SIZE];
  lsq_entry_t entries_q[LSQ_SIZE];
  core_backend_pkg::lsq_ptr_t head_ptr_d, head_ptr_q;
  core_backend_pkg::lsq_ptr_t tail_ptr_d, tail_ptr_q;
  core_backend_pkg::lsu_exec_packet_t lsu_packet_d[LSU_CNT];
  logic lsu_valid_d[LSU_CNT];

`ifndef SYNTHESIS
  longint unsigned perf_dispatch_cnt;
  longint unsigned perf_commit_cnt;
  longint unsigned perf_addr_update_cnt;
  longint unsigned perf_data_update_cnt;
  longint unsigned perf_forward_cnt;
  longint unsigned perf_recover_cnt;
  longint unsigned perf_full_cycle_cnt;
  longint unsigned perf_occupancy_cycles;
`endif

  assign dispatch_i.free_cnt = core_backend_pkg::lsq_size_t'(LSQ_SIZE) -
      get_count(head_ptr_q, tail_ptr_q);
  assign dispatch_i.next_idx = tail_ptr_q[core_conf_pkg::LSQ_LOG_SIZE - 1 : 0];
  assign tail_ptr = tail_ptr_q;

  always_comb begin
    core_backend_pkg::lsq_size_t count;

    // default
    count = get_count(head_ptr_q, tail_ptr_q);
    cmt_resp_io.valid_cnt = '0;
    cmt_resp_io.entries = '{default: '0};

    // normal dataflow
    cmt_resp_io.valid_cnt = get_head_cnt(count);
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_backend_pkg::lsq_size_t'(i) < count) begin
        cmt_resp_io.entries[i] =
            entries_q[head_ptr_q[core_conf_pkg::LSQ_LOG_SIZE - 1 : 0] + core_backend_pkg::lsq_idx_t'(i)];
      end
    end

    // control overwrite
  end

  always_comb begin
    // default
    for (int i = 0; i < LSU_CNT; i++) begin
      fwd_i.valid[i] = 1'b0;
      fwd_i.data[i] = '0;
    end

    // normal dataflow
    for (int i = 0; i < LSU_CNT; i++) begin
      fwd_i.valid[i] = get_forward_valid(
        entries_q,
        head_ptr_q,
        tail_ptr_q,
        fwd_i.idx[i],
        fwd_i.addr[i],
        fwd_i.size[i]
      );
      fwd_i.data[i] = get_forward_data(
        entries_q,
        head_ptr_q,
        tail_ptr_q,
        fwd_i.idx[i],
        fwd_i.addr[i],
        fwd_i.size[i]
      );
    end

    // control overwrite
  end

  always_comb begin
    logic has_older_store;
    logic has_older_load;
    logic lsu_ready;
    logic lsu_valid;
    core_backend_pkg::lsq_idx_t lsu_idx;

    // default
    entries_d = entries_q;
    head_ptr_d = head_ptr_q;
    tail_ptr_d = tail_ptr_q;
    lsu_packet_d = lsu_packet_o.exec_packet;
    lsu_valid_d = lsu_packet_o.valid;
    has_older_store = 1'b0;
    has_older_load = 1'b0;
    lsu_ready = 1'b0;
    lsu_valid = 1'b0;
    lsu_idx = '0;

    // normal dataflow
    for (int i = 0; i < LSU_CNT; i++) begin
      if (lsu_packet_o.consume[i]) begin
        lsu_valid_d[i] = 1'b0;
      end
    end
    lsu_ready = !lsu_packet_o.valid[0];

    if (addr_update_i.valid) begin
      entries_d[addr_update_i.entry_idx].addr = addr_update_i.addr;
      entries_d[addr_update_i.entry_idx].addr_valid = 1'b1;
      entries_d[addr_update_i.entry_idx].dst_reg = addr_update_i.dst_reg;
      entries_d[addr_update_i.entry_idx].instr = addr_update_i.instr;
      entries_d[addr_update_i.entry_idx].rob_idx = addr_update_i.rob_idx;
      entries_d[addr_update_i.entry_idx].instr_mask = addr_update_i.instr_mask;
      entries_d[addr_update_i.entry_idx].strobe =
          get_strobe(entries_q[addr_update_i.entry_idx].size, addr_update_i.addr);
      if (addr_update_i.data_valid) begin
        entries_d[addr_update_i.entry_idx].data = align_store_data(
          addr_update_i.data,
          entries_q[addr_update_i.entry_idx].size,
          addr_update_i.addr
        );
        entries_d[addr_update_i.entry_idx].data_valid = 1'b1;
      end
    end

    if (lsu_ready) begin
      for (int off = 0; off < LSQ_SIZE; off++) begin
        core_backend_pkg::lsq_idx_t entry_idx;

        if (!lsu_valid && core_backend_pkg::lsq_size_t'(off) < get_count(head_ptr_q, tail_ptr_q)) begin
          entry_idx = core_backend_pkg::lsq_idx_t'(head_ptr_q + core_backend_pkg::lsq_ptr_t'(off));
          if (is_lsu_candidate(entries_q[entry_idx])) begin
            lsu_valid = 1'b1;
            lsu_idx = entry_idx;
          end
        end
      end
    end

    if (lsu_valid) begin
      lsu_valid_d[0] = 1'b1;
      lsu_packet_d[0] = make_lsu_packet(entries_q[lsu_idx], lsu_idx);
      entries_d[lsu_idx].issued = 1'b1;
    end

    for (int i = 0; i < LSU_CNT; i++) begin
      if (data_update_i.valid[i]) begin
        entries_d[data_update_i.entry_idx[i]].data = data_update_i.data[i];
        entries_d[data_update_i.entry_idx[i]].data_valid = 1'b1;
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

    for (int i = 0; i < LSQ_SIZE; i++) begin
      entries_d[i].possible_hazard = 1'b0;
    end
    for (int off = 0; off < LSQ_SIZE; off++) begin
      core_backend_pkg::lsq_idx_t entry_idx;

      if (core_backend_pkg::lsq_size_t'(off) < get_count(head_ptr_d, tail_ptr_d)) begin
        entry_idx = core_backend_pkg::lsq_idx_t'(head_ptr_d + core_backend_pkg::lsq_ptr_t'(off));
        if (entries_d[entry_idx].valid) begin
          unique case (entries_d[entry_idx].ls_type)
            core_common_pkg::LS_STORE: begin
              entries_d[entry_idx].possible_hazard = has_older_store;
              has_older_store = 1'b1;
            end
            core_common_pkg::LS_LOAD: begin
              entries_d[entry_idx].possible_hazard = has_older_store || has_older_load;
              has_older_load = 1'b1;
            end
            default: begin
              entries_d[entry_idx].possible_hazard = 1'b0;
            end
          endcase
        end
      end
    end

    // control overwrite
    if (pipeline_ctrl_i.valid) begin
      for (int i = 0; i < LSQ_SIZE; i++) begin
        if (entries_d[i].valid) begin
          if (core_backend_pkg::ctrl_flush_packet(pipeline_ctrl_i.ctrl, entries_d[i].instr_mask)) begin
            entries_d[i] = '0;
          end else begin
            entries_d[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(pipeline_ctrl_i.ctrl, entries_d[i].instr_mask);
          end
        end
      end
      for (int i = 0; i < LSU_CNT; i++) begin
        if (lsu_valid_d[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(pipeline_ctrl_i.ctrl, lsu_packet_d[i].instr_mask)) begin
            lsu_valid_d[i] = 1'b0;
            lsu_packet_d[i] = '0;
          end else begin
            lsu_packet_d[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(pipeline_ctrl_i.ctrl, lsu_packet_d[i].instr_mask);
          end
        end
      end
    end
    if (recover_i.valid) begin
      tail_ptr_d = recover_i.lsq_tail;
      for (int i = 0; i < LSQ_SIZE; i++) begin
        if (!is_live_idx(core_backend_pkg::lsq_idx_t'(i), head_ptr_q, recover_i.lsq_tail)) begin
          entries_d[i] = '0;
        end
      end
      has_older_store = 1'b0;
      has_older_load = 1'b0;
      for (int i = 0; i < LSQ_SIZE; i++) begin
        entries_d[i].possible_hazard = 1'b0;
      end
      for (int off = 0; off < LSQ_SIZE; off++) begin
        core_backend_pkg::lsq_idx_t entry_idx;

        if (core_backend_pkg::lsq_size_t'(off) < get_count(head_ptr_d, tail_ptr_d)) begin
          entry_idx = core_backend_pkg::lsq_idx_t'(head_ptr_d + core_backend_pkg::lsq_ptr_t'(off));
          if (entries_d[entry_idx].valid) begin
            unique case (entries_d[entry_idx].ls_type)
              core_common_pkg::LS_STORE: begin
                entries_d[entry_idx].possible_hazard = has_older_store;
                has_older_store = 1'b1;
              end
              core_common_pkg::LS_LOAD: begin
                entries_d[entry_idx].possible_hazard = has_older_store || has_older_load;
                has_older_load = 1'b1;
              end
              default: begin
                entries_d[entry_idx].possible_hazard = 1'b0;
              end
            endcase
          end
        end
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      entries_q <= '{default: '0};
      head_ptr_q <= '0;
      tail_ptr_q <= '0;
      lsu_packet_o.exec_packet <= '{default: '0};
      lsu_packet_o.valid <= '{default: 1'b0};
    end else begin
      entries_q <= entries_d;
      head_ptr_q <= head_ptr_d;
      tail_ptr_q <= tail_ptr_d;
      lsu_packet_o.exec_packet <= lsu_packet_d;
      lsu_packet_o.valid <= lsu_valid_d;
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    int unsigned dispatch_cnt;
    int unsigned data_update_cnt;
    int unsigned forward_cnt;

    dispatch_cnt = 0;
    data_update_cnt = 0;
    forward_cnt = 0;
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      dispatch_cnt += int'(dispatch_i.valid[i]);
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      data_update_cnt += int'(data_update_i.valid[i]);
      forward_cnt += int'(fwd_i.valid[i]);
    end

    if (rst) begin
      perf_dispatch_cnt <= '0;
      perf_commit_cnt <= '0;
      perf_addr_update_cnt <= '0;
      perf_data_update_cnt <= '0;
      perf_forward_cnt <= '0;
      perf_recover_cnt <= '0;
      perf_full_cycle_cnt <= '0;
      perf_occupancy_cycles <= '0;
    end else begin
      perf_dispatch_cnt <= perf_dispatch_cnt + longint'(dispatch_cnt);
      perf_commit_cnt <= perf_commit_cnt + longint'(cmt_resp_io.cmt_cnt);
      perf_addr_update_cnt <= perf_addr_update_cnt + longint'(addr_update_i.valid);
      perf_data_update_cnt <= perf_data_update_cnt + longint'(data_update_cnt);
      perf_forward_cnt <= perf_forward_cnt + longint'(forward_cnt);
      perf_recover_cnt <= perf_recover_cnt + longint'(recover_i.valid);
      perf_full_cycle_cnt <= perf_full_cycle_cnt +
          longint'(get_count(head_ptr_q, tail_ptr_q) == core_backend_pkg::lsq_size_t'(LSQ_SIZE));
      perf_occupancy_cycles <= perf_occupancy_cycles + longint'(get_count(head_ptr_q, tail_ptr_q));
    end
  end
`endif

  function automatic core_backend_pkg::lsq_size_t get_count(
    input core_backend_pkg::lsq_ptr_t head_ptr,
    input core_backend_pkg::lsq_ptr_t tail_ptr
  );
    return core_backend_pkg::lsq_size_t'(tail_ptr - head_ptr);
  endfunction

  function automatic lsq_entry_t make_entry(input core_common_pkg::instr_packet_t instr_packet);
    return '{
      valid: 1'b1,
      ls_type: instr_packet.generic_instr.instr.ls_instr.ls_type,
      size: instr_packet.generic_instr.instr.ls_instr.size,
      strobe: '0,
      addr_valid: 1'b0,
      data_valid: instr_packet.generic_instr.instr.ls_instr.ls_type == core_common_pkg::LS_LOAD,
      issued: 1'b0,
      possible_hazard: instr_packet.generic_instr.instr.ls_instr.ls_type == core_common_pkg::LS_LOAD,
      addr: '0,
      data: '0,
      dst_reg: '0,
      instr: instr_packet.generic_instr.instr.ls_instr,
      instr_mask: '0,
      rob_idx: '0
    };
  endfunction

  function automatic core_common_pkg::issue_size_t get_head_cnt(
    input core_backend_pkg::lsq_size_t count
  );
    return count < core_backend_pkg::lsq_size_t'(core_conf_pkg::ISSUE_WIDTH) ?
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

  function automatic logic get_forward_valid(
    input lsq_entry_t entries[LSQ_SIZE],
    input core_backend_pkg::lsq_ptr_t head_ptr,
    input core_backend_pkg::lsq_ptr_t tail_ptr,
    input core_backend_pkg::lsq_idx_t idx,
    input common::addr_t addr,
    input common::msize_t size
  );
    common::strobe_t load_strobe;
    common::strobe_t covered_strobe;

    load_strobe = get_strobe(size, addr);
    covered_strobe = '0;
    for (int off = 0; off < LSQ_SIZE; off++) begin
      core_backend_pkg::lsq_idx_t entry_idx;

      if (core_backend_pkg::lsq_size_t'(off) >= get_count(head_ptr, tail_ptr)) begin
        return (covered_strobe & load_strobe) == load_strobe;
      end
      entry_idx = core_backend_pkg::lsq_idx_t'(head_ptr + core_backend_pkg::lsq_ptr_t'(off));
      if (entry_idx == idx) begin
        return (covered_strobe & load_strobe) == load_strobe;
      end
      if (get_forward_match(entries[entry_idx], addr)) begin
        covered_strobe |= entries[entry_idx].strobe;
      end
    end
    return (covered_strobe & load_strobe) == load_strobe;
  endfunction

  function automatic common::word_t get_forward_data(
    input lsq_entry_t entries[LSQ_SIZE],
    input core_backend_pkg::lsq_ptr_t head_ptr,
    input core_backend_pkg::lsq_ptr_t tail_ptr,
    input core_backend_pkg::lsq_idx_t idx,
    input common::addr_t addr,
    input common::msize_t size
  );
    common::word_t data;

    `UNUSED_OK(size);
    data = '0;
    for (int off = 0; off < LSQ_SIZE; off++) begin
      core_backend_pkg::lsq_idx_t entry_idx;

      if (core_backend_pkg::lsq_size_t'(off) >= get_count(head_ptr, tail_ptr)) begin
        return data;
      end
      entry_idx = core_backend_pkg::lsq_idx_t'(head_ptr + core_backend_pkg::lsq_ptr_t'(off));
      if (entry_idx == idx) begin
        return data;
      end
      if (get_forward_match(entries[entry_idx], addr)) begin
        for (int byte_idx = 0; byte_idx < 8; byte_idx++) begin
          if (entries[entry_idx].strobe[byte_idx]) begin
            data[byte_idx*8+:8] = entries[entry_idx].data[byte_idx*8+:8];
          end
        end
      end
    end
    return data;
  endfunction

  function automatic logic get_forward_match(
    input lsq_entry_t entry,
    input common::addr_t addr
  );
    return entry.valid &&
        entry.ls_type == core_common_pkg::LS_STORE &&
        entry.addr_valid &&
        entry.data_valid &&
        entry.addr[common::XLEN - 1 : 3] == addr[common::XLEN - 1 : 3];
  endfunction

  function automatic logic is_lsu_candidate(input lsq_entry_t entry);
    return entry.valid &&
        !entry.issued &&
        entry.addr_valid &&
        entry.data_valid &&
        !entry.possible_hazard;
  endfunction

  function automatic core_backend_pkg::lsu_exec_packet_t make_lsu_packet(
    input lsq_entry_t entry,
    input core_backend_pkg::lsq_idx_t idx
  );
    return '{
      addr: entry.addr,
      store_data: entry.data,
      dst_reg: entry.dst_reg,
      instr: entry.instr,
      rob_idx: entry.rob_idx,
      lsq_idx: idx,
      instr_mask: entry.instr_mask
    };
  endfunction

  function automatic logic get_addr_overlap(
    input lsq_entry_t store_entry,
    input lsq_entry_t load_entry
  );
    return load_entry.valid &&
        load_entry.addr_valid &&
        store_entry.addr[common::XLEN - 1 : 3] == load_entry.addr[common::XLEN - 1 : 3] &&
        |(store_entry.strobe & get_strobe(load_entry.size, load_entry.addr));
  endfunction

  function automatic logic is_live_idx(
    input core_backend_pkg::lsq_idx_t idx,
    input core_backend_pkg::lsq_ptr_t head_ptr,
    input core_backend_pkg::lsq_ptr_t tail_ptr
  );
    for (int off = 0; off < LSQ_SIZE; off++) begin
      if (core_backend_pkg::lsq_size_t'(off) >= get_count(head_ptr, tail_ptr)) begin
        return 1'b0;
      end
      if (idx == core_backend_pkg::lsq_idx_t'(head_ptr + core_backend_pkg::lsq_ptr_t'(off))) begin
        return 1'b1;
      end
    end
    return 1'b0;
  endfunction

  function automatic common::word_t align_store_data(
    input common::word_t data,
    input common::msize_t size,
    input common::addr_t addr
  );
    `UNUSED_OK(size);
    return data << (int'(addr[2:0]) * 8);
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "dispatched=%0d committed=%0d addr_updates=%0d data_updates=%0d forwards=%0d recovers=%0d full_cycles=%0d occupancy=%0d curr_occupancy=%0d dispatch0=%0b addr_update=%0b data_update0=%0b fwd0=%0b cmt_valid=%0d cmt_cnt=%0d recover=%0b\n",
`ifndef SYNTHESIS
          perf_dispatch_cnt,
          perf_commit_cnt,
          perf_addr_update_cnt,
          perf_data_update_cnt,
          perf_forward_cnt,
          perf_recover_cnt,
          perf_full_cycle_cnt,
          perf_occupancy_cycles,
`else
          0, 0, 0, 0, 0, 0, 0, 0,
`endif
          get_count(head_ptr_q, tail_ptr_q),
          dispatch_i.valid[0],
          addr_update_i.valid,
          data_update_i.valid[0],
          fwd_i.valid[0],
          cmt_resp_io.valid_cnt,
          cmt_resp_io.cmt_cnt,
          recover_i.valid
        )
      );
      core_log_pkg::file_log(
        "load_store_queue",
        $sformatf(
          "count=%0d head=%0d tail=%0d dispatch_valid0=%0b addr_update=%0b addr_idx=%0d data_update0=%0b fwd0=%0b cmt_valid=%0d cmt_cnt=%0d recover=%0b\n",
          get_count(head_ptr_q, tail_ptr_q),
          head_ptr_q,
          tail_ptr_q,
          dispatch_i.valid[0],
          addr_update_i.valid,
          addr_update_i.entry_idx,
          data_update_i.valid[0],
          fwd_i.valid[0],
          cmt_resp_io.valid_cnt,
          cmt_resp_io.cmt_cnt,
          recover_i.valid
        )
      );
    end
  end

endmodule

`endif
