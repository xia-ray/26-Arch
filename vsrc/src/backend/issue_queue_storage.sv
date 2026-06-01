`ifndef BACKEND_ISSUE_QUEUE_STORAGE
`define BACKEND_ISSUE_QUEUE_STORAGE

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module issue_queue_storage
import core_conf_pkg::ISSUE_QUEUE_LOG_SIZE;
import core_conf_pkg::ISSUE_QUEUE_SIZE;
import core_backend_pkg::issue_packet_t;
import core_backend_pkg::issue_queue_entry_t;
(
  input logic clk, rst,
  // status
  output logic full,
  output issue_queue_entry_t entries[ISSUE_QUEUE_SIZE - 1 : 0],
  // register new packet
  input logic regist,
  input issue_packet_t new_packet,
  // wake up
  input logic[ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs1,
  input logic[ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs2,
  // select
  input logic select[ISSUE_QUEUE_SIZE - 1 : 0]
);

logic[ISSUE_QUEUE_LOG_SIZE - 1 : 0] free_slot;
always_comb begin : free_slot_finder
  free_slot = '0;
  full = 1'b1;
  for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
    if (!entries[i].valid) begin
      free_slot = i[ISSUE_QUEUE_LOG_SIZE - 1 : 0];
      full = 1'b0;
      break;
    end
  end
end

always_ff @(posedge clk) begin : issue_driver
  if (rst) begin
    // reset
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      entries[i].valid <= 1'b0;
    end
  end else begin
    // wake up
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      entries[i].packet.rs1_ready <= entries[i].packet.rs1_ready
        | wakeup_rs1[i];
      entries[i].packet.rs2_ready <= entries[i].packet.rs2_ready
        | wakeup_rs2[i];
    end
    // register new packet after wakeup updates so its initial ready bits survive
    if (regist) begin
      if (full) $error("Trying to register instructions into a full issue queue.");
      entries[free_slot].valid <= 1'b1;
      entries[free_slot].packet <= new_packet;
    end
    // select
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (select[i]) entries[i].valid <= 1'b0;
    end
  end
end

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("issue_queue_storage", $sformatf(
    "rst=%0b full=%0b regist=%0b free_slot=%0d\n",
    rst, full, regist, free_slot));
  for (int i = 0; i < ISSUE_QUEUE_SIZE; i++)
    core_log_pkg::file_log("issue_queue_storage", $sformatf(
      "entry[%0d] valid=%0b rs1_ready=%0b rs2_ready=%0b type=%0d rob=%0d prs1=%0d prs2=%0d pdst_wen=%0b pdst=%0d select=%0b wake1=%0b wake2=%0b\n",
      i, entries[i].valid, entries[i].packet.rs1_ready,
      entries[i].packet.rs2_ready, entries[i].packet.instr.instr_type,
      entries[i].packet.reorder_buffer_idx, entries[i].packet.reg_path.src.rs1,
      entries[i].packet.reg_path.src.rs2, entries[i].packet.reg_path.dst.wen,
      entries[i].packet.reg_path.dst.rd, select[i], wakeup_rs1[i], wakeup_rs2[i]));
end

endmodule

`endif
