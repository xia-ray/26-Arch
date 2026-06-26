`ifndef BACKEND_CREG_FILE_SV
`define BACKEND_CREG_FILE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/backend/interface.sv"
`endif

module creg_file
  import core_conf_pkg::ISSUE_WIDTH;
(
    input logic clk,
    crf_write.receive wreq_i
);

  common::word_t regs_q[31];

  always_ff @(posedge clk) begin
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (wreq_i.valid[i] && wreq_i.rd[i] != '0) begin
        regs_q[wreq_i.rd[i] - 1'b1] <= wreq_i.data[i];
      end
    end
  end

  always_ff @(posedge clk) begin
    core_log_pkg::perf_log(
      $sformatf("%m"),
      $sformatf(
        "write0=%0b write1=%0b\n",
        wreq_i.valid[0],
        core_conf_pkg::ISSUE_WIDTH > 1 ? wreq_i.valid[1] : 1'b0
      )
    );
    core_log_pkg::file_log(
      "creg_file",
      $sformatf(
        "write0=%0b rd0=%0d data0=%016h write1=%0b rd1=%0d data1=%016h\n",
        wreq_i.valid[0],
        wreq_i.rd[0],
        wreq_i.data[0],
        core_conf_pkg::ISSUE_WIDTH > 1 ? wreq_i.valid[1] : 1'b0,
        core_conf_pkg::ISSUE_WIDTH > 1 ? wreq_i.rd[1] : '0,
        core_conf_pkg::ISSUE_WIDTH > 1 ? wreq_i.data[1] : '0
      )
    );
  end

endmodule

`endif
