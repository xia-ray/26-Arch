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
import core_backend_pkg::issue_packet_t;
import core_backend_pkg::issue_queue_entry_t;
import core_backend_pkg::alu_issue_packet_t;
import core_backend_pkg::mul_issue_packet_t;
import core_backend_pkg::div_issue_packet_t;
(
  input logic clk, rst,
  // physical register file status (for register source ready bits)
  input core_backend_pkg::preg_status_t preg_status,
  // physical register file updates (for register source ready bits)
  input core_backend_pkg::preg_wreq_t preg_wreq,
  // rob status (for rob order)
  input core_backend_pkg::reorder_buffer_idx_t reorder_buffer_head,
  // status
  output logic full,
  // register new packet
  input logic regist,
  input issue_packet_t new_packet,
  // alu
  input logic alu_issue_packet_ack[ALU_CNT - 1 : 0],
  output alu_issue_packet_t alu_issue_packet[ALU_CNT - 1 : 0],
  output logic alu_issue_packet_valid[ALU_CNT - 1 : 0],
  // mul
  input logic mul_issue_packet_ack[MUL_CNT - 1 : 0],
  output mul_issue_packet_t mul_issue_packet[MUL_CNT - 1 : 0],
  output logic mul_issue_packet_valid[MUL_CNT - 1 : 0],
  // div
  input logic div_issue_packet_ack[DIV_CNT - 1 : 0],
  output div_issue_packet_t div_issue_packet[DIV_CNT - 1 : 0],
  output logic div_issue_packet_valid[DIV_CNT - 1 : 0]
);

issue_packet_t new_packet_with_ready;
issue_queue_entry_t entries[ISSUE_QUEUE_SIZE - 1 : 0];
logic[ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs1, wakeup_rs2;
logic select[ISSUE_QUEUE_SIZE - 1 : 0];

function automatic logic preg_ready_with_wb(
  input core_backend_pkg::preg_addr_t preg
);
  return preg_status[preg].valid ||
    (preg_wreq.en && preg_wreq.rd == preg);
endfunction

always_comb begin : new_packet_ready_driver
  new_packet_with_ready = new_packet;
  new_packet_with_ready.rs1_ready =
    preg_ready_with_wb(new_packet.reg_path.src.rs1);
  new_packet_with_ready.rs2_ready =
    new_packet.reg_path.src.use_imm ||
    preg_ready_with_wb(new_packet.reg_path.src.rs2);
end

issue_queue_storage issue_queue_storage_inst(
  .clk(clk),
  .rst(rst),
  .full(full),
  .entries(entries),
  .regist(regist),
  .new_packet(new_packet_with_ready),
  .wakeup_rs1(wakeup_rs1),
  .wakeup_rs2(wakeup_rs2),
  .select(select)
);

issue_queue_wakeup issue_queue_wakeup_inst(
  .entries(entries),
  .preg_wreq(preg_wreq),
  .wakeup_rs1(wakeup_rs1),
  .wakeup_rs2(wakeup_rs2)
);

issue_queue_select issue_queue_select_inst(
  .entries(entries),
  .reorder_buffer_head(reorder_buffer_head),
  .select(select),
  .alu_issue_packet_ack(alu_issue_packet_ack),
  .alu_issue_packet(alu_issue_packet),
  .alu_issue_packet_valid(alu_issue_packet_valid),
  .mul_issue_packet_ack(mul_issue_packet_ack),
  .mul_issue_packet(mul_issue_packet),
  .mul_issue_packet_valid(mul_issue_packet_valid),
  .div_issue_packet_ack(div_issue_packet_ack),
  .div_issue_packet(div_issue_packet),
  .div_issue_packet_valid(div_issue_packet_valid)
);
  
endmodule

`endif
