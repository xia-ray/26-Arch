`ifndef BACKEND_EXEC_BUFFER_SV
`define BACKEND_EXEC_BUFFER_SV

`ifdef VERILATOR
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`endif

module exec_buffer
#(
    parameter type ExecPacketT = core_backend_pkg::alu_exec_packet_t
) (
    input logic clk, rst,
    input logic valid_i,
    output logic consume_o,
    input ExecPacketT exec_packet_i,
    input logic ctrl_i,
    input core_backend_pkg::ctrl_data_t ctrl_data_i,
    output logic valid_o,
    input logic consume_i,
    output ExecPacketT exec_packet_o,
    output logic ctrl_o,
    output core_backend_pkg::ctrl_data_t ctrl_data_o,
    output logic avail_o
);

  ExecPacketT packet_d, packet_q;
  logic valid_d, valid_q;

`ifndef SYNTHESIS
  longint unsigned perf_input_valid_cnt;
  longint unsigned perf_input_accept_cnt;
  longint unsigned perf_output_valid_cnt;
  longint unsigned perf_output_consume_cnt;
  longint unsigned perf_buffered_cycle_cnt;
  longint unsigned perf_stall_cnt;
`endif

  assign valid_o = valid_q || valid_i;
  assign consume_o = valid_i && get_input_ready(valid_q);
  assign exec_packet_o = get_output_packet(packet_q, exec_packet_i, valid_q);
  assign ctrl_o = ctrl_i;
  assign ctrl_data_o = ctrl_data_i;
  assign avail_o = get_input_ready(valid_q);

  always_comb begin
    logic accept_input;

    // default
    valid_d = valid_q;
    packet_d = packet_q;
    accept_input = consume_o;

    // normal dataflow
    if (consume_i) begin
      valid_d = 1'b0;
    end

    if (accept_input) begin
      packet_d = exec_packet_i;
      if (valid_q || !consume_i) begin
        valid_d = 1'b1;
      end
    end

    // control overwrite
    if (ctrl_i && valid_d) begin
      if (core_backend_pkg::ctrl_flush_packet(ctrl_data_i, packet_d.instr_mask)) begin
        valid_d = 1'b0;
      end else begin
        packet_d.instr_mask = core_backend_pkg::ctrl_apply_mask(ctrl_data_i, packet_d.instr_mask);
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      valid_q <= 1'b0;
      packet_q <= '0;
    end else begin
      valid_q <= valid_d;
      packet_q <= packet_d;
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_input_valid_cnt <= '0;
      perf_input_accept_cnt <= '0;
      perf_output_valid_cnt <= '0;
      perf_output_consume_cnt <= '0;
      perf_buffered_cycle_cnt <= '0;
      perf_stall_cnt <= '0;
    end else begin
      perf_input_valid_cnt <= perf_input_valid_cnt + longint'(valid_i);
      perf_input_accept_cnt <= perf_input_accept_cnt + longint'(consume_o);
      perf_output_valid_cnt <= perf_output_valid_cnt + longint'(valid_o);
      perf_output_consume_cnt <= perf_output_consume_cnt + longint'(consume_i);
      perf_buffered_cycle_cnt <= perf_buffered_cycle_cnt + longint'(valid_q);
      perf_stall_cnt <= perf_stall_cnt + longint'(valid_i && !consume_o);
    end
  end
`endif

  function automatic logic get_input_ready(input logic buffered_valid);
    return !buffered_valid;
  endfunction

  function automatic ExecPacketT get_selected_packet(
    input ExecPacketT buffered_packet,
    input ExecPacketT input_packet,
    input logic buffered_valid
  );
    return buffered_valid ? buffered_packet : input_packet;
  endfunction

  function automatic ExecPacketT get_output_packet(
    input ExecPacketT buffered_packet,
    input ExecPacketT input_packet,
    input logic buffered_valid
  );
    return get_selected_packet(buffered_packet, input_packet, buffered_valid);
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "input_valid=%0d input_accept=%0d output_valid=%0d output_consume=%0d buffered_cycles=%0d stalls=%0d busy=%0b valid_i=%0b valid_o=%0b consume_i=%0b avail=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_input_valid_cnt,
          perf_input_accept_cnt,
          perf_output_valid_cnt,
          perf_output_consume_cnt,
          perf_buffered_cycle_cnt,
          perf_stall_cnt,
`else
          0, 0, 0, 0, 0, 0,
`endif
          valid_q,
          valid_i,
          valid_o,
          consume_i,
          avail_o,
          ctrl_i
        )
      );
      core_log_pkg::file_log(
        "exec_buffer",
        $sformatf(
          "valid_i=%0b consume_o=%0b valid_q=%0b valid_d=%0b valid_o=%0b consume_i=%0b avail=%0b ctrl=%0b\n",
          valid_i,
          consume_o,
          valid_q,
          valid_d,
          valid_o,
          consume_i,
          avail_o,
          ctrl_i
        )
      );
    end
  end

endmodule

`endif
