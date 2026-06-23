`ifndef BACKEND_EXEC_BUFFER_SV
`define BACKEND_EXEC_BUFFER_SV

`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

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
  core_backend_pkg::ctrl_data_t ctrl_data_d, ctrl_data_q;
  logic ctrl_d, ctrl_q;
  logic valid_d, valid_q;

  assign valid_o = valid_q || valid_i;
  assign consume_o = valid_i && get_input_ready(valid_q);
  assign exec_packet_o = get_output_packet(packet_q, exec_packet_i, valid_q);
  assign ctrl_o = ctrl_q;
  assign ctrl_data_o = ctrl_data_q;
  assign avail_o = get_input_ready(valid_q);

  always_comb begin
    logic accept_input;

    // default
    valid_d = valid_q;
    packet_d = packet_q;
    ctrl_d = ctrl_i;
    ctrl_data_d = ctrl_data_i;
    accept_input = consume_o;

    // normal dataflow
    if (consume_i) begin
      valid_d = 1'b0;
    end

    if (accept_input && (valid_q || !consume_i)) begin
      valid_d = 1'b1;
      packet_d = exec_packet_i;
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
      ctrl_q <= 1'b0;
      ctrl_data_q <= '0;
    end else begin
      valid_q <= valid_d;
      packet_q <= packet_d;
      ctrl_q <= ctrl_d;
      ctrl_data_q <= ctrl_data_d;
    end
  end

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
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "busy=%0b valid_i=%0b valid_o=%0b consume_i=%0b avail=%0b ctrl=%0b\n",
          valid_q,
          valid_i,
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
