`ifndef BACKEND_ISSUE_QUEUE_STORAGE_SV
`define BACKEND_ISSUE_QUEUE_STORAGE_SV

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
    input logic clk_i,
    input logic rst_i,
    // status
    output logic full_o,
    output issue_queue_entry_t entries_o[ISSUE_QUEUE_SIZE - 1 : 0],
    // register new packet
    input logic regist_i,
    input issue_packet_t new_packet_i,
    // wake up
    input logic [ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs1_i,
    input logic [ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs2_i,
    // select_i
    input logic select_i[ISSUE_QUEUE_SIZE - 1 : 0]
);

  logic [ISSUE_QUEUE_LOG_SIZE - 1 : 0] free_slot;
  always_comb begin : free_slot_finder
    free_slot = '0;
    full_o = 1'b1;
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (!entries_o[i].valid) begin
        free_slot = i[ISSUE_QUEUE_LOG_SIZE-1 : 0];
        full_o = 1'b0;
        break;
      end
    end
  end

  always_ff @(posedge clk_i) begin : issue_driver
    if (rst_i) begin
      // reset
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        entries_o[i].valid <= 1'b0;
      end
    end else begin
      // wake up
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        entries_o[i].packet.rs1_ready <= entries_o[i].packet.rs1_ready | wakeup_rs1_i[i];
        entries_o[i].packet.rs2_ready <= entries_o[i].packet.rs2_ready | wakeup_rs2_i[i];
      end
      // register new packet after wakeup updates so its initial ready bits survive
      if (regist_i) begin
        if (full_o) $error("Trying to register instructions into a full_o issue queue.");
        entries_o[free_slot].valid  <= 1'b1;
        entries_o[free_slot].packet <= new_packet_i;
      end
      // select_i
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        if (select_i[i]) entries_o[i].valid <= 1'b0;
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log(
        "issue_queue_storage", $sformatf(
        "rst_i=%0b full_o=%0b regist_i=%0b free_slot=%0d\n", rst_i, full_o, regist_i, free_slot));
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++)
    core_log_pkg::file_log("issue_queue_storage", $sformatf(
                           "entry[%0d] valid=%0b rs1_ready=%0b rs2_ready=%0b type=%0d rob=%0d prs1=%0d prs2=%0d pdst_wen=%0b pdst=%0d select_i=%0b wake1=%0b wake2=%0b\n",
                           i,
                           entries_o[i].valid,
                           entries_o[i].packet.rs1_ready,
                           entries_o[i].packet.rs2_ready,
                           entries_o[i].packet.instr.instr_type,
                           entries_o[i].packet.reorder_buffer_idx,
                           entries_o[i].packet.reg_path.src.rs1,
                           entries_o[i].packet.reg_path.src.rs2,
                           entries_o[i].packet.reg_path.dst.wen,
                           entries_o[i].packet.reg_path.dst.rd,
                           select_i[i],
                           wakeup_rs1_i[i],
                           wakeup_rs2_i[i]
                           ));
  end

endmodule

`endif
