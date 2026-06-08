`ifndef BACKEND_ISSUE_QUEUE_SV
`define BACKEND_ISSUE_QUEUE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/issue_queue_storage.sv"
`include "src/backend/issue_queue_wakeup.sv"
`include "src/backend/issue_queue_select.sv"

module issue_queue
  import core_conf_pkg::ISSUE_QUEUE_LOG_SIZE;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::fu_lane_t;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_queue_entry_t;
(
    input logic clk_i,
    input logic rst_i,
    // physical register file status (for register source ready bits)
    input core_backend_pkg::preg_status_t preg_status_i,
    // physical register file updates (for register source ready bits)
    input core_backend_pkg::preg_wreq_t preg_wreq_i,
    // rob status (for rob order)
    input core_backend_pkg::reorder_buffer_idx_t reorder_buffer_head_i,
    // status
    output logic full_o,
    // register new packet
    input logic regist_i,
    input issue_packet_t new_packet_i,
    // register read
    input logic issue_packet_ack_i,
    output issue_packet_t issue_packet_o,
    output fu_lane_t issue_packet_lane_o,
    output logic issue_packet_valid_o,
    // execution buffers
    input logic alu_available_i[ALU_CNT - 1 : 0],
    input logic mul_available_i[MUL_CNT - 1 : 0],
    input logic div_available_i[DIV_CNT - 1 : 0],
    input logic lsu_available_i[LSU_CNT - 1 : 0]
);

  issue_packet_t new_packet_with_ready;
  issue_queue_entry_t entries[ISSUE_QUEUE_SIZE - 1 : 0];
  logic [ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs1, wakeup_rs2;
  logic select[ISSUE_QUEUE_SIZE - 1 : 0];

  function automatic logic preg_ready_with_wb(input core_backend_pkg::preg_addr_t preg);
    return preg_status_i[preg].valid || (preg_wreq_i.en && preg_wreq_i.rd == preg);
  endfunction

  always_comb begin : new_packet_ready_driver
    new_packet_with_ready = new_packet_i;
    new_packet_with_ready.rs1_ready = preg_ready_with_wb(new_packet_i.reg_path.src.rs1);
    new_packet_with_ready.rs2_ready = !new_packet_i.reg_path.src.use_rs2 ||
        preg_ready_with_wb(new_packet_i.reg_path.src.rs2);
  end

  issue_queue_storage issue_queue_storage_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .full_o(full_o),
      .entries_o(entries),
      .regist_i(regist_i),
      .new_packet_i(new_packet_with_ready),
      .wakeup_rs1_i(wakeup_rs1),
      .wakeup_rs2_i(wakeup_rs2),
      .select_i(select)
  );

  issue_queue_wakeup issue_queue_wakeup_i (
      .entries_i(entries),
      .preg_wreq_i(preg_wreq_i),
      .wakeup_rs1_o(wakeup_rs1),
      .wakeup_rs2_o(wakeup_rs2)
  );

  issue_queue_select issue_queue_select_i (
      .entries_i(entries),
      .reorder_buffer_head_i(reorder_buffer_head_i),
      .select_o(select),
      .issue_packet_ack_i(issue_packet_ack_i),
      .issue_packet_o(issue_packet_o),
      .issue_packet_lane_o(issue_packet_lane_o),
      .issue_packet_valid_o(issue_packet_valid_o),
      .alu_available_i(alu_available_i),
      .mul_available_i(mul_available_i),
      .div_available_i(div_available_i),
      .lsu_available_i(lsu_available_i)
  );

endmodule

`endif
