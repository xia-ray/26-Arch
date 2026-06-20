`ifndef BACKEND_CREG_FILE_SV
`define BACKEND_CREG_FILE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "src/backend/interface.sv"

module creg_file
  import core_conf_pkg::ISSUE_WIDTH;
(
    input logic clk_i,
    crf_write.receive wreq_i[ISSUE_WIDTH]
);

  common::word_t regs_q[31];

  always_ff @(posedge clk_i) begin
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (wreq_i[i].valid && wreq_i[i].rd != '0) begin
        regs_q[wreq_i[i].rd - 1'b1] <= wreq_i[i].data;
      end
    end
  end

endmodule

`endif
