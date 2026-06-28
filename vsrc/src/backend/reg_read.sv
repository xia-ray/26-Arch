`ifndef BACKEND_REG_READ_SV
`define BACKEND_REG_READ_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module reg_read
  import core_conf_pkg::ISSUE_WIDTH;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::rr_iq_packet_t;
(
    input logic clk, rst,
    // pipeline register
    dispatch_rr_reg.dst issue_packet_i,
    rr_iq_reg.src rr_iq_o,
    // prf read
    prf_read.req preg_read_o,
    // bypass
    input core_backend_pkg::bypass_status_t bypass_status_i
);

  rr_iq_packet_t packet_d[ISSUE_WIDTH];
  core_common_pkg::issue_size_t valid_cnt_d;

`ifndef SYNTHESIS
  longint unsigned perf_input_cnt;
  longint unsigned perf_consume_cnt;
  longint unsigned perf_output_cnt;
  longint unsigned perf_ctrl_cnt;
`endif

  always_comb begin
    core_common_pkg::issue_size_t consume_cnt;
    core_common_pkg::issue_size_t accept_cnt;
    logic rr_iq_empty_or_consumed;
    rr_iq_packet_t remaining_packet[ISSUE_WIDTH];
    rr_iq_packet_t ctrl_packet[ISSUE_WIDTH];
    core_common_pkg::issue_size_t ctrl_cnt;
    logic [core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0] ctrl_idx;

    // default
    packet_d = rr_iq_o.packet;
    valid_cnt_d = rr_iq_o.valid_cnt;
    consume_cnt = rr_iq_o.consume_cnt;
    accept_cnt = '0;
    rr_iq_empty_or_consumed = 1'b0;
    remaining_packet = '{default: '0};
    ctrl_packet = '{default: '0};
    ctrl_cnt = '0;
    ctrl_idx = '0;

    issue_packet_i.consume_cnt = '0;
    issue_packet_i.ctrl = rr_iq_o.ctrl;
    issue_packet_i.ctrl_data = rr_iq_o.ctrl_data;

    if (consume_cnt > rr_iq_o.valid_cnt) begin
      consume_cnt = rr_iq_o.valid_cnt;
    end
    rr_iq_empty_or_consumed = rr_iq_o.valid_cnt == '0 || consume_cnt == rr_iq_o.valid_cnt;

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      remaining_packet[i] = get_remaining_packet(rr_iq_o.packet, consume_cnt, i);
    end

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (rr_iq_empty_or_consumed) begin
        preg_read_o.rs1[i] = issue_packet_i.issue_packet[i].reg_path.src.rs1;
        preg_read_o.rs2[i] = issue_packet_i.issue_packet[i].reg_path.src.use_rs2 ?
            issue_packet_i.issue_packet[i].reg_path.src.rs2 :
            '0;
      end else begin
        preg_read_o.rs1[i] = remaining_packet[i].packet.reg_path.src.rs1;
        preg_read_o.rs2[i] = remaining_packet[i].packet.reg_path.src.use_rs2 ?
            remaining_packet[i].packet.reg_path.src.rs2 :
            '0;
      end
    end

    // normal dataflow
    valid_cnt_d = rr_iq_o.valid_cnt - consume_cnt;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      packet_d[i] = remaining_packet[i];
      if (core_common_pkg::issue_size_t'(i) < valid_cnt_d) begin
        packet_d[i] = refresh_packet(
          remaining_packet[i],
          preg_read_o.data1[i],
          preg_read_o.data2[i],
          preg_read_o.ready1[i],
          preg_read_o.ready2[i]
        );
      end
    end

    if (rr_iq_empty_or_consumed) begin
      accept_cnt = issue_packet_i.valid_cnt;
      issue_packet_i.consume_cnt = accept_cnt;
      valid_cnt_d = accept_cnt;
      packet_d = '{default: '0};
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        if (core_common_pkg::issue_size_t'(i) < accept_cnt) begin
          packet_d[i] = make_rr_iq_packet(
            issue_packet_i.issue_packet[i],
            preg_read_o.data1[i],
            preg_read_o.data2[i],
            preg_read_o.ready1[i],
            preg_read_o.ready2[i]
          );
        end
      end
    end

    // control overwrite
    if (issue_packet_i.ctrl) begin
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        if (core_common_pkg::issue_size_t'(i) < valid_cnt_d) begin
          if (core_backend_pkg::ctrl_flush_packet(
              issue_packet_i.ctrl_data, packet_d[i].packet.instr_mask)) begin
            packet_d[i] = '0;
          end else begin
            ctrl_idx = ctrl_cnt[core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0];
            ctrl_packet[ctrl_idx] = packet_d[i];
            ctrl_packet[ctrl_idx].packet.instr_mask =
                core_backend_pkg::ctrl_apply_mask(
                  issue_packet_i.ctrl_data, packet_d[i].packet.instr_mask
                );
            ctrl_cnt++;
          end
        end
      end
      packet_d = ctrl_packet;
      valid_cnt_d = ctrl_cnt;
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      rr_iq_o.packet <= '{default: '0};
      rr_iq_o.valid_cnt <= '0;
    end else begin
      rr_iq_o.packet <= packet_d;
      rr_iq_o.valid_cnt <= valid_cnt_d;
    end
  end

  function automatic rr_iq_packet_t make_rr_iq_packet(
    input issue_packet_t packet,
    input common::word_t prf_data1,
    input common::word_t prf_data2,
    input logic prf_ready1,
    input logic prf_ready2
  );
    rr_iq_packet_t rr_iq_packet;
    common::word_t rs1_data;
    common::word_t rs2_data;
    logic rs1_data_valid;
    logic rs2_data_valid;

    rs1_data_valid = get_forward_data(packet.reg_path.src.rs1, rs1_data);
    if (!rs1_data_valid && prf_ready1) begin
      rs1_data_valid = 1'b1;
      rs1_data = prf_data1;
    end

    rs2_data_valid = 1'b0;
    rs2_data = '0;
    if (!packet.reg_path.src.use_rs2) begin
      rs2_data_valid = 1'b1;
      rs2_data = packet.reg_path.src.imm;
    end else begin
      rs2_data_valid = get_forward_data(packet.reg_path.src.rs2, rs2_data);
      if (!rs2_data_valid && prf_ready2) begin
        rs2_data_valid = 1'b1;
        rs2_data = prf_data2;
      end
    end

    rr_iq_packet = '{
      valid: 1'b1,
      rs1_ready: prf_ready1 || rs1_data_valid,
      rs2_ready: !packet.reg_path.src.use_rs2 ||
          prf_ready2 ||
          rs2_data_valid,
      rs1_data_valid: rs1_data_valid,
      rs2_data_valid: rs2_data_valid,
      rs1_data: rs1_data,
      rs2_data: rs2_data,
      packet: packet
    };
    return rr_iq_packet;
  endfunction

  function automatic rr_iq_packet_t refresh_packet(
    input rr_iq_packet_t packet_i,
    input common::word_t prf_data1,
    input common::word_t prf_data2,
    input logic prf_ready1,
    input logic prf_ready2
  );
    rr_iq_packet_t packet;
    common::word_t data;
    logic data_valid;

    packet = packet_i;
    data = '0;
    data_valid = 1'b0;

    if (packet.valid && !packet.rs1_data_valid) begin
      data_valid = get_forward_data(packet.packet.reg_path.src.rs1, data);
      if (data_valid) begin
        packet.rs1_ready = 1'b1;
        packet.rs1_data_valid = 1'b1;
        packet.rs1_data = data;
      end else if (prf_ready1) begin
        packet.rs1_ready = 1'b1;
        packet.rs1_data_valid = 1'b1;
        packet.rs1_data = prf_data1;
      end
    end

    if (packet.valid && !packet.rs2_data_valid) begin
      if (!packet.packet.reg_path.src.use_rs2) begin
        packet.rs2_ready = 1'b1;
        packet.rs2_data_valid = 1'b1;
        packet.rs2_data = packet.packet.reg_path.src.imm;
      end else begin
        data_valid = get_forward_data(packet.packet.reg_path.src.rs2, data);
        if (data_valid) begin
          packet.rs2_ready = 1'b1;
          packet.rs2_data_valid = 1'b1;
          packet.rs2_data = data;
        end else if (prf_ready2) begin
          packet.rs2_ready = 1'b1;
          packet.rs2_data_valid = 1'b1;
          packet.rs2_data = prf_data2;
        end
      end
    end

    return packet;
  endfunction

  function automatic logic get_forward_data(
    input core_backend_pkg::preg_addr_t rs,
    output common::word_t data
  );
    data = '0;
    if (rs == '0) begin
      return 1'b1;
    end
    if (bypass_status_i.valid[rs]) begin
      data = bypass_status_i.data[rs];
      return 1'b1;
    end
    return 1'b0;
  endfunction

  function automatic rr_iq_packet_t get_remaining_packet(
    input rr_iq_packet_t packet[ISSUE_WIDTH],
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

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_input_cnt <= '0;
      perf_consume_cnt <= '0;
      perf_output_cnt <= '0;
      perf_ctrl_cnt <= '0;
    end else begin
      perf_input_cnt <= perf_input_cnt + longint'(issue_packet_i.valid_cnt);
      perf_consume_cnt <= perf_consume_cnt + longint'(issue_packet_i.consume_cnt);
      perf_output_cnt <= perf_output_cnt + longint'(rr_iq_o.valid_cnt);
      perf_ctrl_cnt <= perf_ctrl_cnt + longint'(issue_packet_i.ctrl);
    end
  end
`endif

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "inputs=%0d consumed=%0d outputs=%0d ctrl_cnt=%0d in_cnt=%0d consume=%0d out_cnt=%0d out_consume=%0d ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_input_cnt,
          perf_consume_cnt,
          perf_output_cnt,
          perf_ctrl_cnt,
`else
          0, 0, 0, 0,
`endif
          issue_packet_i.valid_cnt,
          issue_packet_i.consume_cnt,
          rr_iq_o.valid_cnt,
          rr_iq_o.consume_cnt,
          issue_packet_i.ctrl
        )
      );
      core_log_pkg::file_log(
        "reg_read",
        $sformatf(
          "in_cnt=%0d consume=%0d out_cnt=%0d out_consume=%0d pc0=%016h rob0=%0d rs1_ready0=%0b rs2_ready0=%0b rs1_data_valid0=%0b rs2_data_valid0=%0b ctrl=%0b\n",
          issue_packet_i.valid_cnt,
          issue_packet_i.consume_cnt,
          rr_iq_o.valid_cnt,
          rr_iq_o.consume_cnt,
          rr_iq_o.packet[0].packet.pc,
          rr_iq_o.packet[0].packet.rob_idx,
          rr_iq_o.packet[0].rs1_ready,
          rr_iq_o.packet[0].rs2_ready,
          rr_iq_o.packet[0].rs1_data_valid,
          rr_iq_o.packet[0].rs2_data_valid,
          issue_packet_i.ctrl
        )
      );
    end
  end

endmodule

`endif
