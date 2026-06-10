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
    uni_com.dst completion_packet_i,
    uni_com.src rob_complete_o,
    uni_com.src preg_wreq_o
);

  core_backend_pkg::completion_packet_t completion_packet;
  core_backend_pkg::preg_wreq_t preg_wreq;

  assign completion_packet = core_backend_pkg::completion_packet_t'(completion_packet_i.data);
  assign preg_wreq = core_backend_pkg::preg_wreq_t'(preg_wreq_o.data);
  assign completion_packet_i.ack = 1'b1;
  assign rob_complete_o.valid = completion_packet_i.valid;
  assign rob_complete_o.data = completion_packet_i.valid ? completion_packet : '0;
  assign preg_wreq_o.valid = completion_packet_i.valid & completion_packet.dst_reg.wen;
  assign preg_wreq_o.data = '{
          en: completion_packet_i.valid & completion_packet.dst_reg.wen,
          rd: completion_packet.dst_reg.rd,
          data: completion_packet.dst_data
      };

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("write_back", $sformatf(
                           "rst_i=%0b valid=%0b ack=%0b cp.dst_wen=%0b cp.dst=%0d cp.data=%016h cp.rob=%0d preg_wreq_o.en=%0b preg_wreq_o.rd=%0d preg_wreq_o.data=%016h rob_complete=%0b\n",
                           rst_i,
                           completion_packet_i.valid,
                           completion_packet_i.ack,
                           completion_packet.dst_reg.wen,
                           completion_packet.dst_reg.rd,
                           completion_packet.dst_data,
                           completion_packet.reorder_buffer_idx,
                           preg_wreq.en,
                           preg_wreq.rd,
                           preg_wreq.data,
                           rob_complete_o.valid
                           ));
  end

endmodule

`endif
