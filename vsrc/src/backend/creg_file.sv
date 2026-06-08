`ifndef BACKEND_CREG_FILE_SV
`define BACKEND_CREG_FILE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module creg_file
  import core_backend_pkg::creg_wreq_t;
(
    input logic clk_i,
    input creg_wreq_t wreq_i
);

  common::word_t regs[30:0];  // x0 is always 0

  always_ff @(posedge clk_i) begin : write_driver
    if (wreq_i.en && wreq_i.rd != 0) regs[wreq_i.rd-1] <= wreq_i.data;
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("creg_file", $sformatf(
                           "w_en=%0b w_rd=%0d w_data=%016h\n", wreq_i.en, wreq_i.rd, wreq_i.data));
    core_log_pkg::file_log("creg_file", "x0=0000000000000000\n");
    for (int i = 0; i < 31; i++)
    core_log_pkg::file_log("creg_file", $sformatf("x%0d=%016h\n", i + 1, regs[i]));
  end

endmodule
;

`endif
