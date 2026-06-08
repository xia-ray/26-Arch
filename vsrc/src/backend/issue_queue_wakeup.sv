`ifndef BACKEND_ISSUE_QUEUE_WAKEUP_SV
`define BACKEND_ISSUE_QUEUE_WAKEUP_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

module issue_queue_wakeup
  import core_conf_pkg::ISSUE_QUEUE_LOG_SIZE;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_queue_entry_t;
(
    // issue queue entries_i
    input issue_queue_entry_t entries_i[ISSUE_QUEUE_SIZE - 1 : 0],
    // physical register file updates
    input core_backend_pkg::preg_wreq_t preg_wreq_i,
    // wake up instructions
    output logic [ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs1_o,
    output logic [ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs2_o
);

  always_comb begin : wakeup_driver
    wakeup_rs1_o = '0;
    wakeup_rs2_o = '0;
    if (preg_wreq_i.en) begin
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        if (preg_wreq_i.rd == entries_i[i].packet.reg_path.src.rs1) wakeup_rs1_o[i] = 1'b1;
        if (entries_i[i].packet.reg_path.src.use_rs2
        & preg_wreq_i.rd == entries_i[i].packet.reg_path.src.rs2)
          wakeup_rs2_o[i] = 1'b1;
      end
    end
  end

endmodule

`endif
