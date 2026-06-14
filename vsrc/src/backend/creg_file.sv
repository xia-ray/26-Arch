`ifndef BACKEND_CREG_FILE_SV
`define BACKEND_CREG_FILE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/uni_com.sv"

module creg_file
  import core_backend_pkg::creg_wreq_t;
(
    input logic clk_i,
    uni_com.dst wreq_i
);

  common::word_t regs[30:0];  // x0 is always 0
  creg_wreq_t wreq;

  assign wreq = creg_wreq_t'(wreq_i.data);
  assign wreq_i.consume = wreq_i.valid;

  always_ff @(posedge clk_i) begin : write_driver
    if (wreq_i.valid && wreq.en && wreq.rd != 0) regs[wreq.rd-1] <= wreq.data;
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log(
        "creg_file", $sformatf(
        "w_en=%0b w_rd=%0d w_data=%016h\n", wreq_i.valid && wreq.en, wreq.rd, wreq.data));
    core_log_pkg::file_log("creg_file", "x0=0000000000000000\n");
    for (int i = 0; i < 31; i++)
    core_log_pkg::file_log("creg_file", $sformatf("x%0d=%016h\n", i + 1, regs[i]));
  end

endmodule
;

`endif
