`ifndef BACKEND_DISPATCH_SV
`define BACKEND_DISPATCH_SV

`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/interface.sv"
`include "src/backend/interface.sv"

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

  issue_packet_t issue_packet_d[ISSUE_WIDTH];
  issue_packet_t issue_packet_q[ISSUE_WIDTH];
  core_common_pkg::issue_size_t valid_cnt_d, valid_cnt_q;

  assign issue_packet_o.valid_cnt = valid_cnt_q;
  assign issue_packet_o.issue_packet = issue_packet_q;

  always_comb begin
    logic instr_valid;
    logic is_ls;
    logic is_br;
    logic ready;
    logic has_space;
    instr_packet_t instr_packet;
    issue_packet_t issue_packet;
    core_common_pkg::issue_size_t consume_cnt;
    core_common_pkg::issue_size_t ctrl_cnt;
    issue_packet_t ctrl_packet[ISSUE_WIDTH];

    // default
    issue_packet_d = issue_packet_q;
    valid_cnt_d = valid_cnt_q;
    instr_packet_i.consume_cnt = '0;
    instr_packet_i.flush = 1'b0;
    instr_packet_i.flush_info = '0;
    rat_dispatch_io.valid = 1'b0;
    rat_dispatch_io.creg_path = '0;
    rob_dispatch_io.valid = '0;
    rob_dispatch_io.instr_packet = '{default: '0};
    lsq_dispatch_io.valid = '0;
    lsq_dispatch_io.instr_packet = '{default: '0};
    step_io.valid = 1'b0;
    issue_packet = '0;
    ctrl_packet = '{default: '0};
    ctrl_cnt = '0;

    // normal dataflow
    consume_cnt = get_consume_cnt(valid_cnt_q, issue_packet_o.consume_cnt);
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      issue_packet_d[i] = get_remaining_packet(issue_packet_q, consume_cnt, i);
    end
    valid_cnt_d = valid_cnt_q - consume_cnt;

    instr_valid = instr_packet_i.valid[0];
    instr_packet = instr_packet_i.instr_packet[0];
    is_ls = instr_packet.generic_instr.instr_type == core_common_pkg::INSTR_LS;
    is_br = instr_packet.generic_instr.instr_type == core_common_pkg::INSTR_BR;
    has_space = valid_cnt_d < core_common_pkg::issue_size_t'(ISSUE_WIDTH);
    ready = instr_valid &&
        has_space &&
        !rat_dispatch_io.full &&
        rob_dispatch_io.free_cnt != '0 &&
        (!is_ls || lsq_dispatch_io.free_cnt != '0) &&
        (!is_br || !step_io.full);

    instr_packet_i.consume_cnt = ready ? core_common_pkg::issue_size_t'(1) : '0;

    rat_dispatch_io.valid = ready;
    rat_dispatch_io.creg_path = instr_packet.reg_path;

    rob_dispatch_io.valid[0] = ready;
    rob_dispatch_io.instr_packet[0] = instr_packet;

    lsq_dispatch_io.valid[0] = ready && is_ls;
    lsq_dispatch_io.instr_packet[0] = instr_packet;

    step_io.valid = ready && is_br;

    issue_packet = '{
      reg_path: rat_dispatch_io.preg_path,
      rs1_ready: 1'b0,
      rs2_ready: 1'b0,
      ls_possible_hazard: is_ls,
      instr: instr_packet.generic_instr,
      pc: instr_packet.pc,
      rob_idx: rob_dispatch_io.next_idx,
      lsq_idx: lsq_dispatch_io.next_idx,
      instr_mask: curr_spec_tag_o.mask,
      spec_mask: is_br ? step_io.spec_mask : '0
    };

    if (ready) begin
      issue_packet_d[valid_cnt_d] = issue_packet;
      valid_cnt_d++;
    end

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
            ctrl_packet[ctrl_cnt] = issue_packet_d[i];
            ctrl_packet[ctrl_cnt].instr_mask = core_backend_pkg::ctrl_apply_mask(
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
    input logic[core_conf_pkg::ISSUE_LOG_WIDTH : 0] consume_cnt
  );
    if (consume_cnt > valid_cnt) begin
      return valid_cnt;
    end
    return core_common_pkg::issue_size_t'(consume_cnt);
  endfunction

  function automatic issue_packet_t get_remaining_packet(
    input issue_packet_t packet[ISSUE_WIDTH],
    input core_common_pkg::issue_size_t consume_cnt,
    input int idx
  );
    int src_idx;

    src_idx = idx + int'(consume_cnt);
    if (src_idx < ISSUE_WIDTH) begin
      return packet[src_idx];
    end
    return '0;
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

endmodule

`endif
