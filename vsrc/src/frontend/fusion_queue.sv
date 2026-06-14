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
  core_common_pkg::br_packet_t ctrl_packet;
  logic flush;
  logic output_ready;
  logic pop_buffer;
  logic push_buffer;
  logic bypass_input;
  assign full =
    st[FUSION_BUFFER_LOG_SIZE - 1 : 0] == ed[FUSION_BUFFER_LOG_SIZE - 1 : 0] &&
    st[FUSION_BUFFER_LOG_SIZE] != ed[FUSION_BUFFER_LOG_SIZE];
  assign empty = st == ed;
  assign output_ready = !instr_packet_o.valid || instr_packet_o.consume;
  assign pop_buffer = output_ready && !empty;
  assign bypass_input = output_ready && empty;
  assign push_buffer = decode_packet_i.valid && decode_packet_i.consume && !bypass_input;
  assign decode_packet_i.consume = decode_packet_i.valid && (!full || pop_buffer || bypass_input);
  // Relay control signal
  assign decode_packet_i.ctrl = instr_packet_o.ctrl;
  assign decode_packet_i.ctrl_data = instr_packet_o.ctrl_data;
  assign ctrl_packet = core_common_pkg::br_packet_t'(instr_packet_o.ctrl_data);
  assign flush = instr_packet_o.ctrl && !ctrl_packet.pred_correct;

  always_ff @(posedge clk_i) begin : buffer_driver
    if (rst_i) begin
      st <= '0;
      ed <= '0;
      instr_packet_o.valid <= 1'b0;
      instr_packet <= '0;
    end else if (flush) begin
      st <= '0;
      ed <= '0;
      instr_packet_o.valid <= 1'b0;
      instr_packet <= '0;
    end else begin
      if (push_buffer) begin : append_to_buffer
        buffer_q[ed[FUSION_BUFFER_LOG_SIZE-1 : 0]] <= decode_packet;
        ed <= ed + 1;
      end : append_to_buffer
      if (output_ready) begin : change_output
        if (pop_buffer) begin
          instr_packet_o.valid <= 1'b1;
          instr_packet <= buffer_q[st[FUSION_BUFFER_LOG_SIZE-1 : 0]];
          st <= st + 1;
        end else if (decode_packet_i.valid && decode_packet_i.consume) begin
          instr_packet_o.valid <= 1'b1;
          instr_packet <= core_common_pkg::instr_packet_t'(decode_packet);
        end else begin
          instr_packet_o.valid <= 1'b0;
        end
      end : change_output
    end
  end

endmodule

`endif
