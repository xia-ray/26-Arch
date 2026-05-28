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
  // issue queue entries
  input issue_queue_entry_t entries[ISSUE_QUEUE_SIZE - 1 : 0],
  // physical register file updates
  input core_backend_pkg::preg_wreq_t preg_wreq,
  // wake up instructions
  output logic[ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs1,
  output logic[ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs2
);

always_comb begin : wakeup_driver
  wakeup_rs1 = '0;
  wakeup_rs2 = '0;
  if (preg_wreq.en) begin
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (preg_wreq.rd == entries[i].packet.reg_path.src.rs1)
        wakeup_rs1[i] = 1'b1;
      if (~entries[i].packet.reg_path.src.use_imm
        & preg_wreq.rd == entries[i].packet.reg_path.src.rs2)
        wakeup_rs2[i] = 1'b1;
    end
  end
end
  
endmodule

`endif