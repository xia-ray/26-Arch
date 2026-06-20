`ifndef BACKEND_WRITE_BACK_SV
`define BACKEND_WRITE_BACK_SV

`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/interface.sv"

module write_back (
    input logic clk, rst,
    pipeline_ctrl.receive pipeline_ctrl_i,
    completion_wb_reg.dst completion_packet_i,
    rob_complete.emit rob_complete_o,
    prf_write.emit preg_wreq_o[core_conf_pkg::ISSUE_WIDTH]
);

  `UNUSED_OK({clk, rst});

  always_comb begin
    // default
    completion_packet_i.consume = completion_packet_i.valid;
    completion_packet_i.ctrl = pipeline_ctrl_i.valid;
    completion_packet_i.ctrl_data = pipeline_ctrl_i.ctrl;
    rob_complete_o.valid_cnt = '0;
    rob_complete_o.rob_indices = '{default: '0};
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      preg_wreq_o[i].valid = 1'b0;
      preg_wreq_o[i].rd = '0;
      preg_wreq_o[i].data = '0;
    end

    // normal dataflow
    rob_complete_o.valid_cnt =
        completion_packet_i.valid ? core_common_pkg::issue_size_t'(1) : '0;
    rob_complete_o.rob_indices[0] = completion_packet_i.completion_packet.rob_idx;

    preg_wreq_o[0].valid =
        completion_packet_i.valid &&
        completion_packet_i.completion_packet.dst_reg.wen;
    preg_wreq_o[0].rd = completion_packet_i.completion_packet.dst_reg.rd;
    preg_wreq_o[0].data = completion_packet_i.completion_packet.dst_data;

    // control overwrite
    if (completion_packet_i.ctrl &&
        core_backend_pkg::ctrl_flush_packet(
          completion_packet_i.ctrl_data,
          completion_packet_i.completion_packet.instr_mask
      )) begin
      rob_complete_o.valid_cnt = '0;
      preg_wreq_o[0].valid = 1'b0;
    end
  end

endmodule

`endif
