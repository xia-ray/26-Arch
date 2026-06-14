`ifndef BACKEND_FN_UNIT_BRU_SV
`define BACKEND_FN_UNIT_BRU_SV

`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/uni_com.sv"

module bru
  import core_common_pkg::BR_BEQ;
  import core_common_pkg::BR_BNE;
  import core_common_pkg::BR_BLT;
  import core_common_pkg::BR_BGE;
  import core_common_pkg::BR_BLTU;
  import core_common_pkg::BR_BGEU;
  import core_backend_pkg::bru_exec_packet_t;
  import core_backend_pkg::br_packet_t;
  import core_backend_pkg::completion_packet_t;
(
    input logic clk_i,
    input logic rst_i,
    uni_com.dst pipeline_ctrl_i,
    uni_com.src pipeline_ctrl_o,
    uni_com.dst exec_packet_i,
    uni_com.src completion_packet_o,
    uni_com.src br_packet_o
);

  bru_exec_packet_t exec_packet;
  completion_packet_t completion_packet_d, completion_packet_q;
  logic take_branch;
  common::addr_t branch_base, branch_sum, branch_target, actual_target;
  br_packet_t br_packet;
  core_backend_pkg::ctrl_t pipeline_ctrl;
  logic exec_flushed;
  logic completion_flushed;

  assign exec_packet = exec_packet_i.data;
  assign pipeline_ctrl = core_backend_pkg::ctrl_t'(pipeline_ctrl_i.data);
  assign exec_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, exec_packet.instr_mask);
  assign completion_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, completion_packet_q.instr_mask);
  assign pipeline_ctrl_o.valid = pipeline_ctrl_i.valid;
  assign pipeline_ctrl_o.data = pipeline_ctrl;
  assign pipeline_ctrl_i.consume = pipeline_ctrl_o.consume;
  assign completion_packet_o.data = completion_packet_q;
  assign br_packet_o.data = br_packet;
  assign br_packet_o.valid = exec_packet_i.valid && !exec_flushed
      && (!completion_packet_o.valid || completion_packet_o.consume);
  assign completion_packet_d = '{
      dst_reg: exec_packet.dst_reg,
      dst_data: exec_packet.src_data.pc + 4,
      reorder_buffer_idx: exec_packet.reorder_buffer_idx,
      instr_mask: pipeline_ctrl_i.valid ?
          core_backend_pkg::ctrl_apply_mask(pipeline_ctrl, exec_packet.instr_mask) :
          exec_packet.instr_mask
  };
  always_comb begin : take_branch_driver
    if (exec_packet.instr.jmp) begin
      take_branch = 1'b1;
    end else begin
      case (exec_packet.instr.br_type)
        BR_BEQ: take_branch =
            exec_packet.src_data.data1 == exec_packet.src_data.data2;
        BR_BNE: take_branch =
            exec_packet.src_data.data1 != exec_packet.src_data.data2;
        BR_BLT: take_branch = $signed(exec_packet.src_data.data1) <
            $signed(exec_packet.src_data.data2);
        BR_BGE: take_branch = $signed(exec_packet.src_data.data1) >=
            $signed(exec_packet.src_data.data2);
        BR_BLTU: take_branch =
            exec_packet.src_data.data1 < exec_packet.src_data.data2;
        BR_BGEU: take_branch =
            exec_packet.src_data.data1 >= exec_packet.src_data.data2;
        default: take_branch = 1'b0;
      endcase
    end
  end : take_branch_driver
  assign branch_base = exec_packet.instr.use_pc ? exec_packet.src_data.pc :
                                                   exec_packet.src_data.data1;
  assign branch_sum = branch_base + $signed(exec_packet.src_data.imm);
  assign branch_target = exec_packet.instr.jmp && !exec_packet.instr.use_pc ?
                         {branch_sum[XLEN-1 : 1], 1'b0} :
                         branch_sum;
  assign actual_target = take_branch ? branch_target : exec_packet.src_data.pc + 4;
  assign br_packet = '{
    pred_correct: actual_target == exec_packet.instr.pred_info.target,
    take_branch:  take_branch,
    origin:       exec_packet.src_data.pc,
    target:       actual_target,
    spec_mask:    exec_packet.spec_mask,
    instr_mask:   exec_packet.instr_mask
  };

  assign exec_packet_i.consume = exec_packet_i.valid &&
      (exec_flushed || (br_packet_o.consume &&
      (!completion_packet_o.valid || completion_packet_o.consume)));

  always_ff @(posedge clk_i) begin
    if (rst_i) begin : reset
      completion_packet_o.valid <= 1'b0;
    end : reset
    else begin : branch_logic
      if (pipeline_ctrl_i.valid && completion_flushed) begin
        completion_packet_o.valid <= 1'b0;
      end else if (pipeline_ctrl_i.valid) begin
        completion_packet_q.instr_mask <= core_backend_pkg::ctrl_apply_mask(
            pipeline_ctrl, completion_packet_q.instr_mask
        );
      end

      if (exec_packet_i.valid
          && br_packet_o.consume
          && (!completion_packet_o.valid
              || completion_packet_o.consume
          )
          && !exec_flushed
      ) begin : append_completion
        completion_packet_o.valid <= 1'b1;
        completion_packet_q <= completion_packet_d;
      end : append_completion
      else if (completion_packet_o.consume) begin : finish_completion
        completion_packet_o.valid <= 1'b0;
      end : finish_completion
    end : branch_logic
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("bru", $sformatf(
                           "rst=%0b valid=%0b consume=%0b br_valid=%0b br_consume=%0b cp_valid=%0b cp_consume=%0b completion_valid=%0b completion_rob=%0d rob=%0d pc=%016h op1=%016h op2=%016h imm=%016h take=%0b pred_target=%016h actual_target=%016h pred_correct=%0b instr_mask=%0h spec_mask=%0h completion_mask=%0h ctrl_valid=%0b ctrl_consume=%0b ctrl_type=%0d ctrl_mask=%0h exec_flushed=%0b completion_flushed=%0b\n",
                           rst_i,
                           exec_packet_i.valid,
                           exec_packet_i.consume,
                           br_packet_o.valid,
                           br_packet_o.consume,
                           completion_packet_o.valid,
                           completion_packet_o.consume,
                           completion_packet_o.valid,
                           completion_packet_q.reorder_buffer_idx,
                           exec_packet.reorder_buffer_idx,
                           exec_packet.src_data.pc,
                           exec_packet.src_data.data1,
                           exec_packet.src_data.data2,
                           exec_packet.src_data.imm,
                           take_branch,
                           exec_packet.instr.pred_info.target,
                           actual_target,
                           br_packet.pred_correct,
                           exec_packet.instr_mask,
                           exec_packet.spec_mask,
                           completion_packet_q.instr_mask,
                           pipeline_ctrl_i.valid,
                           pipeline_ctrl_i.consume,
                           pipeline_ctrl.ctrl_type,
                           pipeline_ctrl.spec_mask,
                           exec_flushed,
                           completion_flushed
                           ));
  end

endmodule

`endif
