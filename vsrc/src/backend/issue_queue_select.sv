`ifndef BACKEND_ISSUE_QUEUE_SELECT_SV
`define BACKEND_ISSUE_QUEUE_SELECT_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

module issue_queue_select
import core_conf_pkg::ISSUE_QUEUE_LOG_SIZE;
import core_conf_pkg::ISSUE_QUEUE_SIZE;
import core_conf_pkg::ALU_CNT;
import core_conf_pkg::MUL_CNT;
import core_conf_pkg::DIV_CNT;
import core_backend_pkg::issue_packet_t;
import core_backend_pkg::issue_queue_entry_t;
(
  // issue queue entries
  input issue_queue_entry_t entries[ISSUE_QUEUE_SIZE - 1 : 0],
  // rob status
  input core_backend_pkg::reorder_buffer_idx_t reorder_buffer_head,
  // select
  output logic select[ISSUE_QUEUE_SIZE - 1 : 0],
  // register read
  input logic issue_packet_ack,
  output issue_packet_t issue_packet,
  output logic issue_packet_valid,
  // execution buffers
  input logic alu_available[ALU_CNT - 1 : 0],
  input logic mul_available[MUL_CNT - 1 : 0],
  input logic div_available[DIV_CNT - 1 : 0]
);

logic candidate_valid;
logic[ISSUE_QUEUE_LOG_SIZE - 1 : 0] candidate_entry;
core_backend_pkg::issue_queue_order_t candidate_order;
core_backend_pkg::issue_queue_order_t entry_order[ISSUE_QUEUE_SIZE - 1 : 0];
logic alu_buffer_available, mul_buffer_available, div_buffer_available;

always_comb begin : order_driver
  for (int i = 0; i < ISSUE_QUEUE_SIZE; i++)
    entry_order[i] = entries[i].packet.reorder_buffer_idx - reorder_buffer_head;
end

always_comb begin : select_driver
  candidate_valid = 1'b0;
  candidate_entry = '0;
  candidate_order = '0;
  alu_buffer_available = 1'b0;
  mul_buffer_available = 1'b0;
  div_buffer_available = 1'b0;
  issue_packet = '0;
  issue_packet_valid = 1'b0;

  for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
    select[i] = 1'b0;
  end
  for (int path = 0; path < ALU_CNT; path++)
    alu_buffer_available |= alu_available[path];
  for (int path = 0; path < MUL_CNT; path++)
    mul_buffer_available |= mul_available[path];
  for (int path = 0; path < DIV_CNT; path++)
    div_buffer_available |= div_available[path];

  if (issue_packet_ack) begin
    for (int entry = 0; entry < ISSUE_QUEUE_SIZE; entry++) begin
      if (entries[entry].valid &&
          entries[entry].packet.rs1_ready &&
          entries[entry].packet.rs2_ready) begin
        case (entries[entry].packet.instr.instr_type)
          core_common_pkg::INSTR_ALU: begin
            if (alu_buffer_available && (!candidate_valid || entry_order[entry] < candidate_order)) begin
              candidate_valid = 1'b1;
              candidate_entry = entry[ISSUE_QUEUE_LOG_SIZE - 1 : 0];
              candidate_order = entry_order[entry];
            end
          end
          core_common_pkg::INSTR_MUL: begin
            if (mul_buffer_available && (!candidate_valid || entry_order[entry] < candidate_order)) begin
              candidate_valid = 1'b1;
              candidate_entry = entry[ISSUE_QUEUE_LOG_SIZE - 1 : 0];
              candidate_order = entry_order[entry];
            end
          end
          core_common_pkg::INSTR_DIV: begin
            if (div_buffer_available && (!candidate_valid || entry_order[entry] < candidate_order)) begin
              candidate_valid = 1'b1;
              candidate_entry = entry[ISSUE_QUEUE_LOG_SIZE - 1 : 0];
              candidate_order = entry_order[entry];
            end
          end
          default: begin
          end
        endcase
      end
    end
  end

  if (candidate_valid) begin
    select[candidate_entry] = 1'b1;
    issue_packet = entries[candidate_entry].packet;
    issue_packet_valid = 1'b1;
  end
end

endmodule;

`endif
