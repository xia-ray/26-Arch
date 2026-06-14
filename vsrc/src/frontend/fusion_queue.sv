`ifndef FRONTEND_FUSION_QUEUE_SV
`define FRONTEND_FUSION_QUEUE_SV

`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"

`include "src/pipeline_com.sv"

module fusion_queue
  import core_conf_pkg::FUSION_BUFFER_LOG_SIZE;
  import core_conf_pkg::FUSION_BUFFER_SIZE;
(
    input logic clk_i,
    input logic rst_i,
    pipeline_com.dst decode_packet_i,
    pipeline_com.src instr_packet_o
);

  core_frontend_pkg::decode_packet_t decode_packet;
  assign decode_packet = decode_packet_i.data;
  core_common_pkg::instr_packet_t instr_packet;
  assign instr_packet_o.data = instr_packet;
  core_frontend_pkg::decode_packet_t buffer_q[FUSION_BUFFER_SIZE - 1 : 0];
  logic [FUSION_BUFFER_LOG_SIZE : 0] st, ed;
  logic full, empty;
  assign full =
    st[FUSION_BUFFER_LOG_SIZE - 1 : 0] == ed[FUSION_BUFFER_LOG_SIZE - 1 : 0] &&
    st[FUSION_BUFFER_LOG_SIZE] != ed[FUSION_BUFFER_LOG_SIZE];
  assign empty = st == ed;
  assign decode_packet_i.consume = decode_packet_i.valid && !full;
  // Relay control signal
  assign decode_packet_i.ctrl = instr_packet_o.ctrl;
  assign decode_packet_i.ctrl_data = instr_packet_o.ctrl_data;

  always_ff @(posedge clk_i) begin : buffer_driver
    if (rst_i) begin
      st <= '0;
      ed <= '0;
      instr_packet_o.valid <= 1'b0;
    end else if (instr_packet_o.ctrl) begin
      st <= '0;
      ed <= '0;
      instr_packet_o.valid <= 1'b0;
    end else begin
      if (decode_packet_i.valid && !full) begin : append_to_buffer
        buffer_q[ed[FUSION_BUFFER_LOG_SIZE-1 : 0]] = decode_packet;
        ed <= ed + 1;
      end : append_to_buffer
      if (!instr_packet_o.valid || instr_packet_o.consume) begin : change_output
        if (empty) instr_packet_o.valid <= 1'b0;
        else begin
          instr_packet_o.valid <= 1'b1;
          instr_packet <= buffer_q[st[FUSION_BUFFER_LOG_SIZE-1 : 0]];
          st <= st + 1;
        end
      end : change_output
    end
  end

endmodule

`endif
