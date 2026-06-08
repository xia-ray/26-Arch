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
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::fu_lane_t;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_queue_entry_t;
(
    // issue queue entries_i
    input issue_queue_entry_t entries_i[ISSUE_QUEUE_SIZE - 1 : 0],
    // rob status
    input core_backend_pkg::reorder_buffer_idx_t reorder_buffer_head_i,
    // select_o
    output logic select_o[ISSUE_QUEUE_SIZE - 1 : 0],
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

  logic candidate_valid;
  logic [ISSUE_QUEUE_LOG_SIZE - 1 : 0] candidate_entry;
  core_backend_pkg::issue_queue_order_t candidate_order;
  core_backend_pkg::issue_queue_order_t entry_order[ISSUE_QUEUE_SIZE - 1 : 0];
  fu_lane_t candidate_lane;
  fu_lane_t entry_lane;
  logic entry_path_available;

  always_comb begin : order_driver
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++)
    entry_order[i] = entries_i[i].packet.reorder_buffer_idx - reorder_buffer_head_i;
  end

  always_comb begin : select_driver
    candidate_valid = 1'b0;
    candidate_entry = '0;
    candidate_order = '0;
    candidate_lane = '0;
    entry_path_available = 1'b0;
    entry_lane = '0;
    issue_packet_o = '0;
    issue_packet_lane_o = '0;
    issue_packet_valid_o = 1'b0;

    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      select_o[i] = 1'b0;
    end

    if (issue_packet_ack_i) begin
      for (int entry = 0; entry < ISSUE_QUEUE_SIZE; entry++) begin
        entry_path_available = 1'b0;
        entry_lane = '0;
        if (entries_i[entry].valid &&
          entries_i[entry].packet.rs1_ready &&
          entries_i[entry].packet.rs2_ready) begin
          case (entries_i[entry].packet.instr.instr_type)
            core_common_pkg::INSTR_ALU: begin
              for (int path = 0; path < ALU_CNT; path++) begin
                if (!entry_path_available && alu_available_i[path]) begin
                  entry_path_available = 1'b1;
                  entry_lane = fu_lane_t'(path);
                end
              end
            end
            core_common_pkg::INSTR_MUL: begin
              for (int path = 0; path < MUL_CNT; path++) begin
                if (!entry_path_available && mul_available_i[path]) begin
                  entry_path_available = 1'b1;
                  entry_lane = fu_lane_t'(path);
                end
              end
            end
            core_common_pkg::INSTR_DIV: begin
              for (int path = 0; path < DIV_CNT; path++) begin
                if (!entry_path_available && div_available_i[path]) begin
                  entry_path_available = 1'b1;
                  entry_lane = fu_lane_t'(path);
                end
              end
            end
            core_common_pkg::INSTR_LS: begin
              for (int path = 0; path < LSU_CNT; path++) begin
                if (!entry_path_available && lsu_available_i[path]) begin
                  entry_path_available = 1'b1;
                  entry_lane = fu_lane_t'(path);
                end
              end
            end
            default: begin
            end
          endcase

          if (entry_path_available && (!candidate_valid || entry_order[entry] < candidate_order)) begin
            candidate_valid = 1'b1;
            candidate_entry = entry[ISSUE_QUEUE_LOG_SIZE-1 : 0];
            candidate_order = entry_order[entry];
            candidate_lane  = entry_lane;
          end
        end
      end
    end

    if (candidate_valid) begin
      select_o[candidate_entry] = 1'b1;
      issue_packet_o = entries_i[candidate_entry].packet;
      issue_packet_lane_o = candidate_lane;
      issue_packet_valid_o = 1'b1;
    end
  end

endmodule
;

`endif
