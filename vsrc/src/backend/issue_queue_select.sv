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
import core_backend_pkg::alu_issue_packet_t;
import core_backend_pkg::mul_issue_packet_t;
import core_backend_pkg::div_issue_packet_t;
(
  // issue queue entries
  input issue_queue_entry_t entries[ISSUE_QUEUE_SIZE - 1 : 0],
  // rob status
  input core_backend_pkg::reorder_buffer_idx_t reorder_buffer_head,
  // select
  output logic select[ISSUE_QUEUE_SIZE - 1 : 0],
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

logic candidate_valid;
logic[ISSUE_QUEUE_LOG_SIZE - 1 : 0] candidate_entry;
core_backend_pkg::issue_queue_order_t candidate_order;
core_backend_pkg::issue_queue_order_t entry_order[ISSUE_QUEUE_SIZE - 1 : 0];
core_common_pkg::instr_type_t candidate_type;
logic alu_available, mul_available, div_available;

always_comb begin : order_driver
  for (int i = 0; i < ISSUE_QUEUE_SIZE; i++)
    entry_order[i] = entries[i].packet.reorder_buffer_idx - reorder_buffer_head;
end

always_comb begin : select_driver
  candidate_valid = 1'b0;
  candidate_entry = '0;
  candidate_order = '0;
  candidate_type = core_common_pkg::INSTR_ALU;
  alu_available = 1'b0;
  mul_available = 1'b0;
  div_available = 1'b0;

  for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
    select[i] = 1'b0;
  end
  for (int i = 0; i < ALU_CNT; i++) begin
    alu_issue_packet[i] = '0;
    alu_issue_packet_valid[i] = 1'b0;
  end
  for (int i = 0; i < MUL_CNT; i++) begin
    mul_issue_packet[i] = '0;
    mul_issue_packet_valid[i] = 1'b0;
  end
  for (int i = 0; i < DIV_CNT; i++) begin
    div_issue_packet[i] = '0;
    div_issue_packet_valid[i] = 1'b0;
  end

  for (int path = 0; path < ALU_CNT; path++)
    alu_available |= alu_issue_packet_ack[path];
  for (int path = 0; path < MUL_CNT; path++)
    mul_available |= mul_issue_packet_ack[path];
  for (int path = 0; path < DIV_CNT; path++)
    div_available |= div_issue_packet_ack[path];

  for (int entry = 0; entry < ISSUE_QUEUE_SIZE; entry++) begin
    if (entries[entry].valid &&
        entries[entry].packet.rs1_ready &&
        entries[entry].packet.rs2_ready) begin
      case (entries[entry].packet.instr.instr_type)
        core_common_pkg::INSTR_ALU: begin
          if (alu_available && (!candidate_valid || entry_order[entry] < candidate_order)) begin
            candidate_valid = 1'b1;
            candidate_entry = entry[ISSUE_QUEUE_LOG_SIZE - 1 : 0];
            candidate_order = entry_order[entry];
            candidate_type = core_common_pkg::INSTR_ALU;
          end
        end
        core_common_pkg::INSTR_MUL: begin
          if (mul_available && (!candidate_valid || entry_order[entry] < candidate_order)) begin
            candidate_valid = 1'b1;
            candidate_entry = entry[ISSUE_QUEUE_LOG_SIZE - 1 : 0];
            candidate_order = entry_order[entry];
            candidate_type = core_common_pkg::INSTR_MUL;
          end
        end
        core_common_pkg::INSTR_DIV: begin
          if (div_available && (!candidate_valid || entry_order[entry] < candidate_order)) begin
            candidate_valid = 1'b1;
            candidate_entry = entry[ISSUE_QUEUE_LOG_SIZE - 1 : 0];
            candidate_order = entry_order[entry];
            candidate_type = core_common_pkg::INSTR_DIV;
          end
        end
        default: begin
        end
      endcase
    end
  end

  if (candidate_valid) begin
    select[candidate_entry] = 1'b1;
    case (candidate_type)
      core_common_pkg::INSTR_ALU: begin
        for (int path = 0; path < ALU_CNT; path++) begin
          if (alu_issue_packet_ack[path] && !alu_issue_packet_valid[path]) begin
            alu_issue_packet[path] = '{
              reg_path:           entries[candidate_entry].packet.reg_path,
              instr:              entries[candidate_entry].packet.instr.instr.alu_instr,
              reorder_buffer_idx: entries[candidate_entry].packet.reorder_buffer_idx
            };
            alu_issue_packet_valid[path] = 1'b1;
          end
        end
      end
      core_common_pkg::INSTR_MUL: begin
        for (int path = 0; path < MUL_CNT; path++) begin
          if (mul_issue_packet_ack[path] && !mul_issue_packet_valid[path]) begin
            mul_issue_packet[path] = '{
              reg_path:           entries[candidate_entry].packet.reg_path,
              instr:              entries[candidate_entry].packet.instr.instr.mul_instr,
              reorder_buffer_idx: entries[candidate_entry].packet.reorder_buffer_idx
            };
            mul_issue_packet_valid[path] = 1'b1;
          end
        end
      end
      core_common_pkg::INSTR_DIV: begin
        for (int path = 0; path < DIV_CNT; path++) begin
          if (div_issue_packet_ack[path] && !div_issue_packet_valid[path]) begin
            div_issue_packet[path] = '{
              reg_path:           entries[candidate_entry].packet.reg_path,
              instr:              entries[candidate_entry].packet.instr.instr.div_instr,
              reorder_buffer_idx: entries[candidate_entry].packet.reorder_buffer_idx
            };
            div_issue_packet_valid[path] = 1'b1;
          end
        end
      end
      default: begin
      end
    endcase
  end
end

endmodule;

`endif
