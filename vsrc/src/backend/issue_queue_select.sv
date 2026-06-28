`ifndef BACKEND_ISSUE_QUEUE_SELECT_SV
`define BACKEND_ISSUE_QUEUE_SELECT_SV

`ifdef VERILATOR
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`endif

module issue_queue_select
  import core_conf_pkg::ISSUE_WIDTH;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
(
    input core_backend_pkg::issue_queue_entry_t entries_i[ISSUE_QUEUE_SIZE],
    input logic alu_available_i[ALU_CNT],
    input logic mul_available_i[MUL_CNT],
    input logic div_available_i[DIV_CNT],
    input logic bru_available_i[BRU_CNT],
    input logic addr_gen_available_i[LSU_CNT],
    output core_common_pkg::issue_size_t select_cnt_o,
    output core_backend_pkg::issue_queue_select_t select_o[ISSUE_WIDTH]
);

  always_comb begin
    logic alu_ready[ISSUE_QUEUE_SIZE];
    logic mul_ready[ISSUE_QUEUE_SIZE];
    logic div_ready[ISSUE_QUEUE_SIZE];
    logic bru_ready[ISSUE_QUEUE_SIZE];
    logic addr_gen_ready[ISSUE_QUEUE_SIZE];
    logic selected[ISSUE_QUEUE_SIZE];
    core_backend_pkg::fu_lane_t selected_lane[ISSUE_QUEUE_SIZE];
    logic [core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0] select_idx;

    // default
    select_cnt_o = '0;
    select_o = '{default: '0};
    alu_ready = '{default: 1'b0};
    mul_ready = '{default: 1'b0};
    div_ready = '{default: 1'b0};
    bru_ready = '{default: 1'b0};
    addr_gen_ready = '{default: 1'b0};
    selected = '{default: 1'b0};
    selected_lane = '{default: '0};
    select_idx = '0;

    // normal dataflow
    for (int entry_idx = 0; entry_idx < ISSUE_QUEUE_SIZE; entry_idx++) begin
      if (is_ready(entries_i[entry_idx])) begin
        unique case (entries_i[entry_idx].packet.instr.instr_type)
          core_common_pkg::INSTR_ALU: alu_ready[entry_idx] = 1'b1;
          core_common_pkg::INSTR_MUL: mul_ready[entry_idx] = 1'b1;
          core_common_pkg::INSTR_DIV: div_ready[entry_idx] = 1'b1;
          core_common_pkg::INSTR_BR: bru_ready[entry_idx] = 1'b1;
          core_common_pkg::INSTR_LS: addr_gen_ready[entry_idx] = 1'b1;
          default: begin
          end
        endcase
      end
    end

    for (int lane = 0; lane < ALU_CNT; lane++) begin
      logic found;

      found = 1'b0;
      if (alu_available_i[lane]) begin
        for (int entry_idx = 0; entry_idx < ISSUE_QUEUE_SIZE; entry_idx++) begin
          if (!found && alu_ready[entry_idx] && !selected[entry_idx]) begin
            selected[entry_idx] = 1'b1;
            selected_lane[entry_idx] = core_backend_pkg::fu_lane_t'(lane);
            found = 1'b1;
          end
        end
      end
    end

    for (int lane = 0; lane < MUL_CNT; lane++) begin
      logic found;

      found = 1'b0;
      if (mul_available_i[lane]) begin
        for (int entry_idx = 0; entry_idx < ISSUE_QUEUE_SIZE; entry_idx++) begin
          if (!found && mul_ready[entry_idx] && !selected[entry_idx]) begin
            selected[entry_idx] = 1'b1;
            selected_lane[entry_idx] = core_backend_pkg::fu_lane_t'(lane);
            found = 1'b1;
          end
        end
      end
    end

    for (int lane = 0; lane < DIV_CNT; lane++) begin
      logic found;

      found = 1'b0;
      if (div_available_i[lane]) begin
        for (int entry_idx = 0; entry_idx < ISSUE_QUEUE_SIZE; entry_idx++) begin
          if (!found && div_ready[entry_idx] && !selected[entry_idx]) begin
            selected[entry_idx] = 1'b1;
            selected_lane[entry_idx] = core_backend_pkg::fu_lane_t'(lane);
            found = 1'b1;
          end
        end
      end
    end

    for (int lane = 0; lane < BRU_CNT; lane++) begin
      logic found;

      found = 1'b0;
      if (bru_available_i[lane]) begin
        for (int entry_idx = 0; entry_idx < ISSUE_QUEUE_SIZE; entry_idx++) begin
          if (!found && bru_ready[entry_idx] && !selected[entry_idx]) begin
            selected[entry_idx] = 1'b1;
            selected_lane[entry_idx] = core_backend_pkg::fu_lane_t'(lane);
            found = 1'b1;
          end
        end
      end
    end

    for (int lane = 0; lane < LSU_CNT; lane++) begin
      logic found;

      found = 1'b0;
      if (addr_gen_available_i[lane]) begin
        for (int entry_idx = 0; entry_idx < ISSUE_QUEUE_SIZE; entry_idx++) begin
          if (!found && addr_gen_ready[entry_idx] && !selected[entry_idx]) begin
            selected[entry_idx] = 1'b1;
            selected_lane[entry_idx] = core_backend_pkg::fu_lane_t'(lane);
            found = 1'b1;
          end
        end
      end
    end

    for (int entry_idx = 0; entry_idx < ISSUE_QUEUE_SIZE; entry_idx++) begin
      if (selected[entry_idx] && select_cnt_o < core_common_pkg::issue_size_t'(ISSUE_WIDTH)) begin
        select_idx = select_cnt_o[core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0];
        select_o[select_idx] = make_select(
          entry_idx,
          int'(selected_lane[entry_idx])
        );
        select_cnt_o++;
      end
    end

    // control overwrite
  end

  function automatic logic is_ready(input core_backend_pkg::issue_queue_entry_t entry);
    return entry.valid &&
        entry.rs1_ready &&
        entry.rs2_ready &&
        entry.rs1_data_valid &&
        entry.rs2_data_valid;
  endfunction

  function automatic core_backend_pkg::issue_queue_select_t make_select(
    input int entry_idx,
    input int lane
  );
    return '{
      valid: 1'b1,
      idx: core_backend_pkg::issue_queue_idx_t'(entry_idx),
      lane: core_backend_pkg::fu_lane_t'(lane)
    };
  endfunction

endmodule

`endif
