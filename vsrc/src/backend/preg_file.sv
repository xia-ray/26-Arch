`ifndef BACKEND_PREG_FILE_SV
`define BACKEND_PREG_FILE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module preg_file
  import core_conf_pkg::PREG_LOG_SIZE;
  import core_conf_pkg::PREG_SIZE;
  import core_backend_pkg::preg_status_t;
  import core_backend_pkg::preg_rreq_t;
  import core_backend_pkg::preg_rresp_t;
  import core_backend_pkg::preg_wreq_t;
  import core_backend_pkg::preg_freq_t;
(
    input logic clk_i,
    input logic rst_i,
    // status_o
    output preg_status_t status_o,
    // read request
    input preg_rreq_t rreq_i,
    output preg_rresp_t rresp_o,
    // write request
    input preg_wreq_t wreq_i,
    // free request
    input preg_freq_t freq_i
);

  /* Types */
  typedef struct packed {
    logic valid;
    common::word_t value;
  } preg_t;

  /* Physical Registers */
  preg_t var_regs[core_conf_pkg::PREG_SIZE - 2 : 0];
  preg_t regs[core_conf_pkg::PREG_SIZE - 1 : 0];
  always_comb begin : regs_driver
    regs[0] = '{valid: 1'b1, value: '0};
    for (int i = 1; i < PREG_SIZE; i++) regs[i] = var_regs[i-1];
  end

  /* Control Logic */
  always_comb begin : status_driver
    for (int i = 0; i < PREG_SIZE; i++) status_o[i].valid = regs[i].valid;
  end
  always_ff @(posedge clk_i) begin : action_driver
    if (rst_i) begin
      rresp_o <= '0;
      for (int i = 1; i < PREG_SIZE; i++) begin
        var_regs[i-1].valid <= i < 32;
        var_regs[i-1].value <= '0;
      end
    end else begin
      // read request
      rresp_o.data1 <= regs[rreq_i.rs1].value;
      rresp_o.data2 <= regs[rreq_i.rs2].value;
      // write request
      if (wreq_i.en && wreq_i.rd != '0)
        var_regs[wreq_i.rd-1] <= '{valid: 1'b1, value: wreq_i.data};
      // free request
      if (freq_i.en && freq_i.addr != 0) var_regs[freq_i.addr-1].valid <= 1'b0;
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("preg_file", $sformatf(
                           "rst_i=%0b rreq_i.rs1=%0d rreq_i.rs2=%0d rresp_o.data1=%016h rresp_o.data2=%016h w_en=%0b w_rd=%0d w_data=%016h f_en=%0b f_addr=%0d\n",
                           rst_i,
                           rreq_i.rs1,
                           rreq_i.rs2,
                           rresp_o.data1,
                           rresp_o.data2,
                           wreq_i.en,
                           wreq_i.rd,
                           wreq_i.data,
                           freq_i.en,
                           freq_i.addr
                           ));
    for (int i = 0; i < PREG_SIZE; i++)
    core_log_pkg::file_log("preg_file", $sformatf(
                           "preg[%0d] valid=%0b value=%016h\n", i, regs[i].valid, regs[i].value));
  end

endmodule
;

`endif
