`ifndef BACKEND_ISSUE_QUEUE_SELECT_SV
`define BACKEND_ISSUE_QUEUE_SELECT_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

module issue_queue_select
  import core_conf_pkg::ISSUE_QUEUE_LOG_SIZE;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::fu_lane_t;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_select_packet_t;
  import core_backend_pkg::issue_queue_entry_t;
(
    sig_com.dst entries_i,
    input logic pipeline_ctrl_valid_i,
    input core_backend_pkg::ctrl_t pipeline_ctrl_i,
    sig_com.dst reorder_buffer_head_i,
    sig_com.dst issue_packet_available_i,
    sig_com.src select_o,
    uni_com.src issue_packet_o,
    sig_com.dst alu_available_i[ALU_CNT - 1 : 0],
    sig_com.dst mul_available_i[MUL_CNT - 1 : 0],
    sig_com.dst div_available_i[DIV_CNT - 1 : 0],
    sig_com.dst bru_available_i[BRU_CNT - 1 : 0],
    sig_com.dst lsu_available_i[LSU_CNT - 1 : 0]
);

  issue_queue_entry_t entries[ISSUE_QUEUE_SIZE - 1 : 0];
  core_backend_pkg::reorder_buffer_idx_t reorder_buffer_head;
  logic [ISSUE_QUEUE_SIZE - 1 : 0] select;
  logic candidate_valid;
  logic [ISSUE_QUEUE_LOG_SIZE - 1 : 0] candidate_entry;
  core_backend_pkg::issue_queue_order_t candidate_order;
  core_backend_pkg::issue_queue_order_t entry_order[ISSUE_QUEUE_SIZE - 1 : 0];
  fu_lane_t candidate_lane;
  fu_lane_t entry_lane;
  logic entry_path_available;
  issue_select_packet_t issue_packet;
  logic alu_available[ALU_CNT - 1 : 0];
  logic mul_available[MUL_CNT - 1 : 0];
  logic div_available[DIV_CNT - 1 : 0];
  logic bru_available[BRU_CNT - 1 : 0];
  logic lsu_available[LSU_CNT - 1 : 0];

  assign reorder_buffer_head = core_backend_pkg::reorder_buffer_idx_t'(reorder_buffer_head_i.data);
  assign select_o.data = select;
  assign issue_packet_o.valid = candidate_valid;
  assign issue_packet_o.data = issue_packet;

  for (genvar i = 0; i < ALU_CNT; i++) begin : gen_alu_available
    assign alu_available[i] = alu_available_i[i].data;
  end
  for (genvar i = 0; i < MUL_CNT; i++) begin : gen_mul_available
    assign mul_available[i] = mul_available_i[i].data;
  end
  for (genvar i = 0; i < DIV_CNT; i++) begin : gen_div_available
    assign div_available[i] = div_available_i[i].data;
  end
  for (genvar i = 0; i < BRU_CNT; i++) begin : gen_bru_available
    assign bru_available[i] = bru_available_i[i].data;
  end
  for (genvar i = 0; i < LSU_CNT; i++) begin : gen_lsu_available
    assign lsu_available[i] = lsu_available_i[i].data;
  end
  for (genvar i = 0; i < ISSUE_QUEUE_SIZE; i++) begin : gen_entries_com
    assign entries[i] = entries_i.data[i];
  end

  always_comb begin : order_driver
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++)
    entry_order[i] = entries[i].packet.reorder_buffer_idx - reorder_buffer_head;
  end

  always_comb begin : select_driver
    candidate_valid = 1'b0;
    candidate_entry = '0;
    candidate_order = '0;
    candidate_lane = '0;
    entry_path_available = 1'b0;
    entry_lane = '0;
    issue_packet = '0;

    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      select[i] = 1'b0;
    end

    for (int entry = 0; entry < ISSUE_QUEUE_SIZE; entry++) begin
      entry_path_available = 1'b0;
      entry_lane = '0;
      if (entries[entry].valid && entries[entry].packet.rs1_ready &&
          entries[entry].packet.rs2_ready &&
          (entries[entry].packet.instr.instr_type != core_common_pkg::INSTR_LS ||
           !entries[entry].packet.ls_possible_hazard)) begin
        case (entries[entry].packet.instr.instr_type)
          core_common_pkg::INSTR_ALU: begin
            for (int path = 0; path < ALU_CNT; path++) begin
              if (!entry_path_available && alu_available[path]) begin
                entry_path_available = 1'b1;
                entry_lane = fu_lane_t'(path);
              end
            end
          end
          core_common_pkg::INSTR_MUL: begin
            for (int path = 0; path < MUL_CNT; path++) begin
              if (!entry_path_available && mul_available[path]) begin
                entry_path_available = 1'b1;
                entry_lane = fu_lane_t'(path);
              end
            end
          end
          core_common_pkg::INSTR_DIV: begin
            for (int path = 0; path < DIV_CNT; path++) begin
              if (!entry_path_available && div_available[path]) begin
                entry_path_available = 1'b1;
                entry_lane = fu_lane_t'(path);
              end
            end
          end
          core_common_pkg::INSTR_LS: begin
            for (int path = 0; path < LSU_CNT; path++) begin
              if (!entry_path_available && lsu_available[path]) begin
                entry_path_available = 1'b1;
                entry_lane = fu_lane_t'(path);
              end
            end
          end
          core_common_pkg::INSTR_BR: begin
            for (int path = 0; path < BRU_CNT; path++) begin
              if (!entry_path_available && bru_available[path]) begin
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

    if (candidate_valid) begin
      select[candidate_entry] = issue_packet_available_i.data;
      issue_packet = '{packet: entries[candidate_entry].packet, lane: candidate_lane};
    end
  end

endmodule
;

`endif
