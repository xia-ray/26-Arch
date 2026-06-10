`ifndef BACKEND_ISSUE_QUEUE_STORAGE_SV
`define BACKEND_ISSUE_QUEUE_STORAGE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

module issue_queue_storage
  import core_conf_pkg::ISSUE_QUEUE_LOG_SIZE;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_queue_entry_t;
(
    input logic clk_i,
    input logic rst_i,
    sig_com.src full_o,
    sig_com.src entries_o,
    uni_com.dst regist_i,
    sig_com.dst wakeup_rs1_i,
    sig_com.dst wakeup_rs2_i,
    sig_com.dst select_i
);

  logic [ISSUE_QUEUE_LOG_SIZE - 1 : 0] free_slot;
  issue_queue_entry_t entries[ISSUE_QUEUE_SIZE - 1 : 0];
  issue_packet_t new_packet;
  logic [ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs1;
  logic [ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs2;
  logic [ISSUE_QUEUE_SIZE - 1 : 0] select;
  logic full;

  assign full_o.data = full;
  assign regist_i.ack = !full;
  assign new_packet = issue_packet_t'(regist_i.data);
  assign wakeup_rs1 = wakeup_rs1_i.data;
  assign wakeup_rs2 = wakeup_rs2_i.data;
  assign select = select_i.data;

  for (genvar i = 0; i < ISSUE_QUEUE_SIZE; i++) begin : gen_entries_com
    assign entries_o.data[i] = entries[i];
  end

  always_comb begin : free_slot_finder
    free_slot = '0;
    full = 1'b1;
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (!entries[i].valid) begin
        free_slot = i[ISSUE_QUEUE_LOG_SIZE-1 : 0];
        full = 1'b0;
        break;
      end
    end
  end

  always_ff @(posedge clk_i) begin : issue_driver
    if (rst_i) begin
      // reset
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        entries[i].valid <= 1'b0;
      end
    end else begin
      // wake up
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        entries[i].packet.rs1_ready <= entries[i].packet.rs1_ready | wakeup_rs1[i];
        entries[i].packet.rs2_ready <= entries[i].packet.rs2_ready | wakeup_rs2[i];
      end
      // register new packet after wakeup updates so its initial ready bits survive
      if (regist_i.valid && regist_i.ack) begin
        if (full) $error("Trying to register instructions into a full_o issue queue.");
        entries[free_slot].valid  <= 1'b1;
        entries[free_slot].packet <= new_packet;
      end
      // select_i
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        if (select[i]) entries[i].valid <= 1'b0;
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log(
        "issue_queue_storage", $sformatf(
        "rst_i=%0b full_o=%0b regist_i=%0b free_slot=%0d\n", rst_i, full, regist_i.valid, free_slot
        ));
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++)
    core_log_pkg::file_log("issue_queue_storage", $sformatf(
                           "entry[%0d] valid=%0b rs1_ready=%0b rs2_ready=%0b type=%0d rob=%0d prs1=%0d prs2=%0d pdst_wen=%0b pdst=%0d select_i=%0b wake1=%0b wake2=%0b\n",
                           i,
                           entries[i].valid,
                           entries[i].packet.rs1_ready,
                           entries[i].packet.rs2_ready,
                           entries[i].packet.instr.instr_type,
                           entries[i].packet.reorder_buffer_idx,
                           entries[i].packet.reg_path.src.rs1,
                           entries[i].packet.reg_path.src.rs2,
                           entries[i].packet.reg_path.dst.wen,
                           entries[i].packet.reg_path.dst.rd,
                           select[i],
                           wakeup_rs1[i],
                           wakeup_rs2[i]
                           ));
  end

endmodule

`endif
