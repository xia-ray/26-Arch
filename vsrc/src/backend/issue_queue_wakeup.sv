`ifndef BACKEND_ISSUE_QUEUE_WAKEUP_SV
`define BACKEND_ISSUE_QUEUE_WAKEUP_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

module issue_queue_wakeup
  import core_conf_pkg::ISSUE_QUEUE_LOG_SIZE;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_queue_entry_t;
(
    sig_com.dst entries_i,
    uni_com.dst preg_wreq_i,
    sig_com.src wakeup_rs1_o,
    sig_com.src wakeup_rs2_o
);

  issue_queue_entry_t entries[ISSUE_QUEUE_SIZE - 1 : 0];
  core_backend_pkg::preg_wreq_t preg_wreq;
  logic [ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs1;
  logic [ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs2;

  assign preg_wreq = core_backend_pkg::preg_wreq_t'(preg_wreq_i.data);
  assign preg_wreq_i.consume = preg_wreq_i.valid;
  assign wakeup_rs1_o.data = wakeup_rs1;
  assign wakeup_rs2_o.data = wakeup_rs2;

  for (genvar i = 0; i < ISSUE_QUEUE_SIZE; i++) begin : gen_entries_com
    assign entries[i] = entries_i.data[i];
  end

  always_comb begin : wakeup_driver
    wakeup_rs1 = '0;
    wakeup_rs2 = '0;
    if (preg_wreq_i.valid && preg_wreq.en) begin
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        if (preg_wreq.rd == entries[i].packet.reg_path.src.rs1) wakeup_rs1[i] = 1'b1;
        if (entries[i].packet.reg_path.src.use_rs2
        & preg_wreq.rd == entries[i].packet.reg_path.src.rs2)
          wakeup_rs2[i] = 1'b1;
      end
    end
  end

endmodule

`endif
