`ifndef BACKEND_WRITE_BACK_SV
`define BACKEND_WRITE_BACK_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/uni_com.sv"

module write_back (
    input logic clk_i,
    input logic rst_i,
    uni_com.dst pipeline_ctrl_i,
    uni_com.src pipeline_ctrl_o,
    uni_com.dst completion_packet_i,
    uni_com.src rob_complete_o,
    uni_com.src preg_wreq_o
);

  core_backend_pkg::completion_packet_t completion_packet;
  core_backend_pkg::preg_wreq_t preg_wreq;
  core_backend_pkg::ctrl_t pipeline_ctrl;
  logic completion_flushed;

  assign completion_packet = core_backend_pkg::completion_packet_t'(completion_packet_i.data);
  assign preg_wreq = core_backend_pkg::preg_wreq_t'(preg_wreq_o.data);
  assign pipeline_ctrl = core_backend_pkg::ctrl_t'(pipeline_ctrl_i.data);
  assign completion_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, completion_packet.instr_mask);

  assign pipeline_ctrl_o.valid = pipeline_ctrl_i.valid;
  assign pipeline_ctrl_o.data = pipeline_ctrl;
  assign pipeline_ctrl_i.consume = pipeline_ctrl_o.consume;

  assign completion_packet_i.consume = completion_packet_i.valid;
  assign rob_complete_o.valid = completion_packet_i.valid && !completion_flushed;
  assign rob_complete_o.data = completion_packet_i.valid ? completion_packet : '0;
  assign preg_wreq_o.valid = completion_packet_i.valid & completion_packet.dst_reg.wen &
      !completion_flushed;
  assign preg_wreq_o.data = '{
          en: completion_packet_i.valid & completion_packet.dst_reg.wen & !completion_flushed,
          rd: completion_packet.dst_reg.rd,
          data: completion_packet.dst_data
      };

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("write_back", $sformatf(
                           "rst=%0b valid=%0b ack=%0b cp.dst_wen=%0b cp.dst=%0d cp.data=%016h cp.rob=%0d cp.mask=%0h preg_wreq.en=%0b preg_wreq.rd=%0d preg_wreq.data=%016h rob_complete=%0b ctrl_valid=%0b ctrl_consume=%0b ctrl_type=%0d ctrl_mask=%0h completion_flushed=%0b\n",
                           rst_i,
                           completion_packet_i.valid,
                           completion_packet_i.consume,
                           completion_packet.dst_reg.wen,
                           completion_packet.dst_reg.rd,
                           completion_packet.dst_data,
                           completion_packet.reorder_buffer_idx,
                           completion_packet.instr_mask,
                           preg_wreq.en,
                           preg_wreq.rd,
                           preg_wreq.data,
                           rob_complete_o.valid,
                           pipeline_ctrl_i.valid,
                           pipeline_ctrl_i.consume,
                           pipeline_ctrl.ctrl_type,
                           pipeline_ctrl.spec_mask,
                           completion_flushed
                           ));
  end

endmodule

`endif
