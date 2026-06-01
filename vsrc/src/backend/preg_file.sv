`ifndef __DISPATCH_PREG_FILE_SV
`define __DISPATCH_PREG_FILE_SV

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
  input logic clk, rst,
  // status
  output preg_status_t status,
  // read request
  input preg_rreq_t rreq,
  output preg_rresp_t rresp,
  // write request
  input preg_wreq_t wreq,
  // free request
  input preg_freq_t freq
);

/* Types */
typedef struct packed {
  logic valid;
  common::word_t value;
} preg_t;

/* Physical Registers */
preg_t var_regs [core_conf_pkg::PREG_SIZE - 2 : 0];
preg_t regs [core_conf_pkg::PREG_SIZE - 1 : 0];
always_comb begin : regs_driver
  regs[0] = '{valid: 1'b1, value: '0};
  for (int i = 1; i < PREG_SIZE; i++)
    regs[i] = var_regs[i - 1];
end

/* Control Logic */
always_comb begin : status_driver
  for (int i = 0; i < PREG_SIZE; i++)
    status[i].valid = regs[i].valid;
end
always_ff @(posedge clk) begin : action_driver
  if (rst) begin
    rresp <= '0;
    for (int i = 1; i < PREG_SIZE; i++) begin
      var_regs[i - 1].valid <= i < 32;
      var_regs[i - 1].value <= '0;
    end
  end else begin
    // read request
    rresp.data1 <= regs[rreq.rs1].value;
    rresp.data2 <= regs[rreq.rs2].value;
    // write request
    if (wreq.en && wreq.rd != '0)
      var_regs[wreq.rd - 1] <= '{
        valid: 1'b1,
        value:wreq.data
      };
    // free request
    if (freq.en && freq.addr != 0)
      var_regs[freq.addr - 1].valid <= 1'b0;
  end
end

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("preg_file", $sformatf(
    "rst=%0b rreq.rs1=%0d rreq.rs2=%0d rresp.data1=%016h rresp.data2=%016h w_en=%0b w_rd=%0d w_data=%016h f_en=%0b f_addr=%0d\n",
    rst, rreq.rs1, rreq.rs2, rresp.data1, rresp.data2,
    wreq.en, wreq.rd, wreq.data, freq.en, freq.addr));
  for (int i = 0; i < PREG_SIZE; i++)
    core_log_pkg::file_log("preg_file", $sformatf(
      "preg[%0d] valid=%0b value=%016h\n", i, regs[i].valid, regs[i].value));
end

endmodule;

`endif
