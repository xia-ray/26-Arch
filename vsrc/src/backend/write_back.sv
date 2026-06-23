`ifndef BACKEND_WRITE_BACK_SV
`define BACKEND_WRITE_BACK_SV

`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"

module write_back (
    input logic clk, rst,
    pipeline_ctrl.receive pipeline_ctrl_i,
    completion_wb_reg.dst completion_packet_i,
    rob_complete.emit rob_complete_o,
    prf_write.emit preg_wreq_o
);

  always_comb begin
    // default
    completion_packet_i.consume = completion_packet_i.valid;
    completion_packet_i.ctrl = pipeline_ctrl_i.valid;
    completion_packet_i.ctrl_data = pipeline_ctrl_i.ctrl;
    rob_complete_o.valid_cnt = '0;
    rob_complete_o.rob_indices = '{default: '0};
    rob_complete_o.dst_data = '{default: '0};
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      preg_wreq_o.valid[i] = 1'b0;
      preg_wreq_o.rd[i] = '0;
      preg_wreq_o.data[i] = '0;
    end

    // normal dataflow
    rob_complete_o.valid_cnt =
        completion_packet_i.valid ? core_common_pkg::issue_size_t'(1) : '0;
    rob_complete_o.rob_indices[0] = completion_packet_i.completion_packet.rob_idx;
    rob_complete_o.dst_data[0] = completion_packet_i.completion_packet.dst_data;

    preg_wreq_o.valid[0] =
        completion_packet_i.valid &&
        completion_packet_i.completion_packet.dst_reg.wen;
    preg_wreq_o.rd[0] = completion_packet_i.completion_packet.dst_reg.rd;
    preg_wreq_o.data[0] = completion_packet_i.completion_packet.dst_data;

    // control overwrite
    if (completion_packet_i.ctrl &&
        core_backend_pkg::ctrl_flush_packet(
          completion_packet_i.ctrl_data,
          completion_packet_i.completion_packet.instr_mask
      )) begin
      rob_complete_o.valid_cnt = '0;
      preg_wreq_o.valid[0] = 1'b0;
    end
  end

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::file_log(
        "write_back",
        $sformatf(
          "completion_valid=%0b consume=%0b rob_complete_cnt=%0d preg_write0=%0b rd0=%0d data0=%016h pipe_ctrl=%0b\n",
          completion_packet_i.valid,
          completion_packet_i.consume,
          rob_complete_o.valid_cnt,
          preg_wreq_o.valid[0],
          preg_wreq_o.rd[0],
          preg_wreq_o.data[0],
          pipeline_ctrl_i.valid
        )
      );
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "completion_valid=%0b consume=%0b rob_complete_cnt=%0d preg_write0=%0b ctrl=%0b\n",
          completion_packet_i.valid,
          completion_packet_i.consume,
          rob_complete_o.valid_cnt,
          preg_wreq_o.valid[0],
          pipeline_ctrl_i.valid
        )
      );
    end
  end

endmodule

`endif
