`ifndef BACKEND_DISPATCH_SV
`define BACKEND_DISPATCH_SV

`ifdef VERILATOR
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/interface.sv"
`include "src/backend/interface.sv"
`endif

module dispatch
  import core_conf_pkg::ISSUE_WIDTH;
  import core_common_pkg::instr_packet_t;
  import core_backend_pkg::issue_packet_t;
(
    input logic clk, rst,
    frontend_backend_reg.dst instr_packet_i,
    dispatch_iq_reg.src issue_packet_o,
    rob_dispatch.req rob_dispatch_io,
    rat_dispatch.req rat_dispatch_io,
    lsq_dispatch.req lsq_dispatch_io,
    input core_backend_pkg::spec_tag_t curr_spec_tag_o,
    spec_step.req step_io
);

  typedef logic[core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0] issue_array_idx_t;

  issue_packet_t issue_packet_d[ISSUE_WIDTH];
  issue_packet_t issue_packet_q[ISSUE_WIDTH];
  core_common_pkg::issue_size_t valid_cnt_d, valid_cnt_q;

`ifndef SYNTHESIS
  longint unsigned perf_input_cycle_cnt;
  longint unsigned perf_dispatch_instr_cnt;
  longint unsigned perf_stall_cnt;
  longint unsigned perf_buf_full_stall_cnt;
  longint unsigned perf_rob_full_stall_cnt;
  longint unsigned perf_lsq_full_stall_cnt;
  longint unsigned perf_rat_full_stall_cnt;
  longint unsigned perf_spec_full_stall_cnt;
`endif

  assign issue_packet_o.valid_cnt = valid_cnt_q;
  assign issue_packet_o.issue_packet = issue_packet_q;

  always_comb begin
    logic stop_dispatch;
    core_common_pkg::issue_size_t consume_cnt;
    core_common_pkg::issue_size_t input_cnt;
    core_common_pkg::issue_size_t queue_space;
    core_common_pkg::issue_size_t dispatch_cnt;
    core_common_pkg::issue_size_t alloc_cnt;
    core_backend_pkg::lsq_size_t lsq_cnt;
    issue_array_idx_t dispatch_idx;
    logic is_ls;
    logic is_br;
    logic alloc_req;

    // default
    rat_dispatch_io.valid_cnt = '0;
    rat_dispatch_io.creg_path = '{default: '0};
    stop_dispatch = 1'b0;
    consume_cnt = '0;
    input_cnt = '0;
    queue_space = '0;
    dispatch_cnt = '0;
    alloc_cnt = '0;
    lsq_cnt = '0;
    dispatch_idx = '0;
    is_ls = 1'b0;
    is_br = 1'b0;
    alloc_req = 1'b0;

    // normal dataflow
    consume_cnt = get_consume_cnt(valid_cnt_q, issue_packet_o.consume_cnt);
    input_cnt = instr_packet_i.valid_cnt;
    queue_space = core_common_pkg::issue_size_t'(ISSUE_WIDTH) -
        (valid_cnt_q - consume_cnt);

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      is_ls = instr_packet_i.instr_packet[i].generic_instr.instr_type == core_common_pkg::INSTR_LS;
      is_br = instr_packet_i.instr_packet[i].generic_instr.instr_type == core_common_pkg::INSTR_BR;
      alloc_req = get_alloc_req(instr_packet_i.instr_packet[i]);

      if (core_common_pkg::issue_size_t'(i) < input_cnt && !stop_dispatch &&
          !issue_packet_o.ctrl) begin
        if (is_br && dispatch_cnt != '0) begin
          stop_dispatch = 1'b1;
        end else if (dispatch_cnt < queue_space &&
            core_backend_pkg::rob_size_t'(dispatch_cnt) < rob_dispatch_io.free_cnt &&
            (!is_ls || lsq_cnt < lsq_dispatch_io.free_cnt) &&
            (!alloc_req || alloc_cnt < rat_dispatch_io.free_cnt) &&
            (!is_br || !step_io.full)) begin
          dispatch_idx = dispatch_cnt[core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0];
          rat_dispatch_io.creg_path[dispatch_idx] = instr_packet_i.instr_packet[i].reg_path;
          dispatch_cnt++;
          if (is_ls) begin
            lsq_cnt++;
          end
          if (alloc_req) begin
            alloc_cnt++;
          end
          if (is_br) begin
            stop_dispatch = 1'b1;
          end
        end else begin
          stop_dispatch = 1'b1;
        end
      end
    end
    rat_dispatch_io.valid_cnt = dispatch_cnt;

    // control overwrite
  end

  always_comb begin
    logic branch_seen;
    logic dispatch_ready;
    core_common_pkg::issue_size_t consume_cnt;
    core_common_pkg::issue_size_t dispatch_cnt;
    core_common_pkg::issue_size_t ctrl_cnt;
    issue_packet_t ctrl_packet[ISSUE_WIDTH];
    core_backend_pkg::lsq_size_t lsq_idx_offset;
    issue_array_idx_t ctrl_idx;
    logic is_ls;
    logic is_br;

    // default
    issue_packet_d = issue_packet_q;
    valid_cnt_d = valid_cnt_q;
    instr_packet_i.consume_cnt = '0;
    instr_packet_i.flush = 1'b0;
    instr_packet_i.flush_info = '0;
    rob_dispatch_io.valid = '0;
    rob_dispatch_io.instr_packet = '{default: '0};
    rob_dispatch_io.preg_dst = '{default: '0};
    rob_dispatch_io.stale_preg_dst = '{default: '0};
    rob_dispatch_io.instr_mask = '{default: '0};
    lsq_dispatch_io.valid = '0;
    lsq_dispatch_io.instr_packet = '{default: '0};
    step_io.valid = 1'b0;
    branch_seen = 1'b0;
    dispatch_ready = 1'b0;
    dispatch_cnt = '0;
    ctrl_packet = '{default: '0};
    ctrl_cnt = '0;
    lsq_idx_offset = '0;
    ctrl_idx = '0;
    is_ls = 1'b0;
    is_br = 1'b0;
    consume_cnt = '0;

    // normal dataflow
    consume_cnt = get_consume_cnt(valid_cnt_q, issue_packet_o.consume_cnt);
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      issue_packet_d[i] = get_remaining_packet(issue_packet_q, consume_cnt, i);
    end
    valid_cnt_d = valid_cnt_q - consume_cnt;
    dispatch_cnt = rat_dispatch_io.valid_cnt;
    dispatch_ready = dispatch_cnt != '0;
    instr_packet_i.consume_cnt = dispatch_ready ? dispatch_cnt : '0;

    if (dispatch_ready) begin
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        is_ls = 1'b0;
        is_br = 1'b0;

        if (core_common_pkg::issue_size_t'(i) < dispatch_cnt) begin
          rob_dispatch_io.instr_packet[i] = instr_packet_i.instr_packet[i];
          lsq_dispatch_io.instr_packet[i] = instr_packet_i.instr_packet[i];
          is_ls = instr_packet_i.instr_packet[i].generic_instr.instr_type == core_common_pkg::INSTR_LS;
          is_br = instr_packet_i.instr_packet[i].generic_instr.instr_type == core_common_pkg::INSTR_BR;
          rob_dispatch_io.valid[i] = 1'b1;
          rob_dispatch_io.preg_dst[i] = rat_dispatch_io.preg_path[i].dst;
          rob_dispatch_io.stale_preg_dst[i] = rat_dispatch_io.stale_reg[i];
          rob_dispatch_io.instr_mask[i] = curr_spec_tag_o.mask;
          lsq_dispatch_io.valid[i] = is_ls;
          issue_packet_d[valid_cnt_d[core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0]] = make_issue_packet(
            rob_dispatch_io.instr_packet[i],
            rat_dispatch_io.preg_path[i],
            core_backend_pkg::rob_idx_t'(rob_dispatch_io.next_idx + core_backend_pkg::rob_ptr_t'(i)),
            core_backend_pkg::lsq_idx_t'(lsq_dispatch_io.next_idx + lsq_idx_offset),
            curr_spec_tag_o.mask,
            is_br ? step_io.spec_mask : '0
          );
          valid_cnt_d++;
          if (is_ls) begin
            lsq_idx_offset++;
          end
          if (is_br) begin
            branch_seen = 1'b1;
          end
        end
      end
    end
    step_io.valid = dispatch_ready && branch_seen;

    // control overwrite
    if (issue_packet_o.ctrl) begin
      instr_packet_i.flush = get_flush(issue_packet_o.ctrl_data);
      instr_packet_i.flush_info = get_flush_info(issue_packet_o.ctrl_data);
      ctrl_cnt = '0;
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        if (core_common_pkg::issue_size_t'(i) < valid_cnt_d) begin
          if (!core_backend_pkg::ctrl_flush_packet(
                issue_packet_o.ctrl_data,
                issue_packet_d[i].instr_mask
              )) begin
            ctrl_idx = ctrl_cnt[core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0];
            ctrl_packet[ctrl_idx] = issue_packet_d[i];
            ctrl_packet[ctrl_idx].instr_mask = core_backend_pkg::ctrl_apply_mask(
              issue_packet_o.ctrl_data,
              issue_packet_d[i].instr_mask
            );
            ctrl_cnt++;
          end
        end
      end
      issue_packet_d = ctrl_packet;
      valid_cnt_d = ctrl_cnt;
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      issue_packet_q <= '{default: '0};
      valid_cnt_q <= '0;
    end else begin
      issue_packet_q <= issue_packet_d;
      valid_cnt_q <= valid_cnt_d;
    end
  end

  function automatic core_common_pkg::issue_size_t get_consume_cnt(
    input core_common_pkg::issue_size_t valid_cnt,
    input core_common_pkg::issue_size_t consume_cnt
  );
    core_common_pkg::issue_size_t cnt;

    cnt = valid_cnt;
    if (consume_cnt > valid_cnt) begin
      cnt = valid_cnt;
    end else begin
      cnt = consume_cnt;
    end
    return cnt;
  endfunction

  function automatic issue_packet_t get_remaining_packet(
    input issue_packet_t packet[ISSUE_WIDTH],
    input core_common_pkg::issue_size_t consume_cnt,
    input int idx
  );
    int src_idx;
    issue_packet_t remaining_packet;

    src_idx = idx + int'(consume_cnt);
    remaining_packet = '0;
    if (src_idx < ISSUE_WIDTH) begin
      remaining_packet = packet[src_idx];
    end
    return remaining_packet;
  endfunction

  function automatic issue_packet_t make_issue_packet(
    input instr_packet_t instr_packet,
    input core_backend_pkg::preg_path_t preg_path,
    input core_backend_pkg::rob_idx_t rob_idx,
    input core_backend_pkg::lsq_idx_t lsq_idx,
    input core_backend_pkg::spec_mask_t instr_mask,
    input core_backend_pkg::spec_mask_t spec_mask
  );
    return '{
      reg_path: preg_path,
      rs1_ready: 1'b0,
      rs2_ready: 1'b0,
      ls_possible_hazard: instr_packet.generic_instr.instr_type == core_common_pkg::INSTR_LS,
      instr: instr_packet.generic_instr,
      pc: instr_packet.pc,
      rob_idx: rob_idx,
      lsq_idx: lsq_idx,
      instr_mask: instr_mask,
      spec_mask: spec_mask
    };
  endfunction

  function automatic logic get_flush(
    input core_backend_pkg::ctrl_data_t ctrl_data
  );
    return ctrl_data.ctrl_type == core_backend_pkg::CTRL_FLUSH;
  endfunction

  function automatic core_common_pkg::flush_info_t get_flush_info(
    input core_backend_pkg::ctrl_data_t ctrl_data
  );
    return '{pc: ctrl_data.br_packet.target};
  endfunction

  function automatic logic get_alloc_req(input instr_packet_t instr_packet);
    return instr_packet.reg_path.dst.wen && instr_packet.reg_path.dst.rd != '0;
  endfunction

  function automatic logic input_has_ls(
    input core_common_pkg::issue_size_t valid_cnt,
    input instr_packet_t instr_packet[ISSUE_WIDTH]
  );
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < valid_cnt &&
          instr_packet[i].generic_instr.instr_type == core_common_pkg::INSTR_LS) begin
        return 1'b1;
      end
    end
    return 1'b0;
  endfunction

  function automatic logic input_has_alloc(
    input core_common_pkg::issue_size_t valid_cnt,
    input instr_packet_t instr_packet[ISSUE_WIDTH]
  );
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < valid_cnt && get_alloc_req(instr_packet[i])) begin
        return 1'b1;
      end
    end
    return 1'b0;
  endfunction

  function automatic logic input_has_br(
    input core_common_pkg::issue_size_t valid_cnt,
    input instr_packet_t instr_packet[ISSUE_WIDTH]
  );
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < valid_cnt &&
          instr_packet[i].generic_instr.instr_type == core_common_pkg::INSTR_BR) begin
        return 1'b1;
      end
    end
    return 1'b0;
  endfunction

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_input_cycle_cnt <= '0;
      perf_dispatch_instr_cnt <= '0;
      perf_stall_cnt <= '0;
      perf_buf_full_stall_cnt <= '0;
      perf_rob_full_stall_cnt <= '0;
      perf_lsq_full_stall_cnt <= '0;
      perf_rat_full_stall_cnt <= '0;
      perf_spec_full_stall_cnt <= '0;
    end else begin
      if (instr_packet_i.valid_cnt != '0) begin
        perf_input_cycle_cnt <= perf_input_cycle_cnt + 1;
        perf_dispatch_instr_cnt <= perf_dispatch_instr_cnt +
            longint'(instr_packet_i.consume_cnt);
        if (instr_packet_i.consume_cnt == '0) begin
          perf_stall_cnt <= perf_stall_cnt + 1;
          perf_buf_full_stall_cnt <= perf_buf_full_stall_cnt +
              longint'(valid_cnt_q == core_common_pkg::issue_size_t'(ISSUE_WIDTH) &&
                  issue_packet_o.consume_cnt == '0);
          perf_rob_full_stall_cnt <= perf_rob_full_stall_cnt +
              longint'(rob_dispatch_io.free_cnt == '0);
          perf_lsq_full_stall_cnt <= perf_lsq_full_stall_cnt +
              longint'(input_has_ls(instr_packet_i.valid_cnt, instr_packet_i.instr_packet) &&
                  lsq_dispatch_io.free_cnt == '0);
          perf_rat_full_stall_cnt <= perf_rat_full_stall_cnt +
              longint'(input_has_alloc(instr_packet_i.valid_cnt, instr_packet_i.instr_packet) &&
                  rat_dispatch_io.free_cnt == '0);
          perf_spec_full_stall_cnt <= perf_spec_full_stall_cnt +
              longint'(input_has_br(instr_packet_i.valid_cnt, instr_packet_i.instr_packet) &&
                  step_io.full);
        end
      end
    end
  end
`endif

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::file_log(
        "dispatch",
        $sformatf(
          "in_valid_cnt=%0d in_consume=%0d pipe_valid=%0d pipe_valid_d=%0d rat_req=%0d rat_free=%0d rob_free=%0d lsq_free=%0d step_valid=%0b ctrl=%0b\n",
          instr_packet_i.valid_cnt,
          instr_packet_i.consume_cnt,
          valid_cnt_q,
          valid_cnt_d,
          rat_dispatch_io.valid_cnt,
          rat_dispatch_io.free_cnt,
          rob_dispatch_io.free_cnt,
          lsq_dispatch_io.free_cnt,
          step_io.valid,
          issue_packet_o.ctrl
        )
      );
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "input_cycles=%0d dispatched=%0d stall=%0d buf_full=%0d rob_full=%0d lsq_full=%0d rat_full=%0d spec_full=%0d in_cnt=%0d in_consume=%0d out_cnt=%0d rat_req=%0d rat_free=%0d rob_free=%0d lsq_free=%0d step=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_input_cycle_cnt,
          perf_dispatch_instr_cnt,
          perf_stall_cnt,
          perf_buf_full_stall_cnt,
          perf_rob_full_stall_cnt,
          perf_lsq_full_stall_cnt,
          perf_rat_full_stall_cnt,
          perf_spec_full_stall_cnt,
`else
          0, 0, 0, 0, 0, 0, 0, 0,
`endif
          instr_packet_i.valid_cnt,
          instr_packet_i.consume_cnt,
          valid_cnt_q,
          rat_dispatch_io.valid_cnt,
          rat_dispatch_io.free_cnt,
          rob_dispatch_io.free_cnt,
          lsq_dispatch_io.free_cnt,
          step_io.valid,
          issue_packet_o.ctrl
        )
      );
    end
  end

endmodule

`endif
