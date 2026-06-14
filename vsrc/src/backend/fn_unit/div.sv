`ifndef BACKEND_FN_UNIT_DIV_SV
`define BACKEND_FN_UNIT_DIV_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/uni_com.sv"

module div
  import core_common_pkg::DIV_OP;
  import core_common_pkg::REM_OP;
  import core_common_pkg::div_op_e;
  import core_backend_pkg::div_exec_packet_t;
  import core_backend_pkg::preg_dst_t;
  import core_backend_pkg::reorder_buffer_idx_t;
  import core_backend_pkg::completion_packet_t;
(
    input logic clk_i,
    input logic rst_i,
    uni_com.dst pipeline_ctrl_i,
    uni_com.src pipeline_ctrl_o,
    uni_com.dst exec_packet_i,
    uni_com.src completion_packet_o
);

  div_exec_packet_t exec_packet;
  completion_packet_t completion_packet;
  div_op_e req_div_op;
  logic req_wd;
  preg_dst_t req_dst_reg;
  reorder_buffer_idx_t req_reorder_buffer_idx;
  core_backend_pkg::spec_mask_t req_instr_mask;
  common::word_t op1, op2, res, abs_op1, abs_op2;
  common::word_t special_quotient, special_remainder, special_result;
  common::word_t quotient, remainder, next_quotient, final_quotient, final_remainder;
  common::word_t divisor;
  common::word_t next_remainder;
  logic [XLEN : 0] shifted_remainder;
  logic [6 : 0] cycles_left;
  logic divide_by_zero, signed_overflow;
  logic op1_negative, op2_negative, quotient_negative, remainder_negative, busy, can_subtract;
  logic can_update;
  core_backend_pkg::ctrl_t pipeline_ctrl;
  logic exec_flushed;
  logic busy_flushed;
  logic completion_flushed;

  assign exec_packet = div_exec_packet_t'(exec_packet_i.data);
  assign pipeline_ctrl = core_backend_pkg::ctrl_t'(pipeline_ctrl_i.data);
  assign exec_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, exec_packet.instr_mask);
  assign busy_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, req_instr_mask);
  assign completion_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, completion_packet.instr_mask);
  assign pipeline_ctrl_o.valid = pipeline_ctrl_i.valid;
  assign pipeline_ctrl_o.data = pipeline_ctrl;
  assign pipeline_ctrl_i.consume = pipeline_ctrl_o.consume;
  assign busy = cycles_left != '0;
  assign can_update = !busy && (!completion_packet_o.valid || completion_packet_o.consume);
  assign exec_packet_i.consume = exec_packet_i.valid && can_update;
  assign completion_packet_o.data = completion_packet;
  assign shifted_remainder = {remainder, quotient[XLEN-1]};
  assign can_subtract = shifted_remainder >= {1'b0, divisor};
  assign next_quotient = can_subtract ? {quotient[XLEN-2 : 0], 1'b1} : {quotient[XLEN-2 : 0], 1'b0};
  assign next_remainder = can_subtract ?
  shifted_remainder[XLEN - 1 : 0] - divisor :
  shifted_remainder[XLEN - 1 : 0];
  assign final_quotient = quotient_negative ? -next_quotient : next_quotient;
  assign final_remainder = remainder_negative ? -next_remainder : next_remainder;

  always_comb begin : operand_driver
    op1 = exec_packet.instr.wd ?
        (exec_packet.instr.sgn ? XLEN'($signed(exec_packet.src_data.data1[31:0])) :
         {32'b0, exec_packet.src_data.data1[31:0]}) : exec_packet.src_data.data1;
    op2 = exec_packet.instr.wd ?
        (exec_packet.instr.sgn ? XLEN'($signed(exec_packet.src_data.data2[31:0])) :
         {32'b0, exec_packet.src_data.data2[31:0]}) : exec_packet.src_data.data2;

    divide_by_zero = op2 == '0;
    signed_overflow = exec_packet.instr.sgn &&
        ((exec_packet.instr.wd &&
          op1 == XLEN'($signed(32'h8000_0000)) && op2 == XLEN'($signed(-32'sd1))) ||
         (!exec_packet.instr.wd && op1 == {1'b1, {(XLEN - 1) {1'b0}}} && op2 == {XLEN{1'b1}}));

    op1_negative = exec_packet.instr.sgn && (
    exec_packet.instr.wd ? exec_packet.src_data.data1[31] :
                         exec_packet.src_data.data1[XLEN - 1]);
    op2_negative = exec_packet.instr.sgn && (
    exec_packet.instr.wd ? exec_packet.src_data.data2[31] :
                         exec_packet.src_data.data2[XLEN - 1]);
    abs_op1 = op1_negative ? -op1 : op1;
    abs_op2 = op2_negative ? -op2 : op2;
    special_quotient = divide_by_zero ? {XLEN{1'b1}} : op1;
    special_remainder = divide_by_zero ? op1 : '0;
    special_result = exec_packet.instr.div_op == DIV_OP ? special_quotient : special_remainder;
    if (exec_packet.instr.wd) special_result = XLEN'($signed(special_result[31:0]));
  end

  always_comb begin : res_driver
    if (req_div_op == DIV_OP) res = final_quotient;
    else res = final_remainder;

    if (req_wd) res = XLEN'($signed(res[31:0]));
  end

  always_ff @(posedge clk_i) begin : shift_divider
    if (rst_i) begin
      completion_packet_o.valid <= 1'b0;
      completion_packet <= '0;
      req_div_op <= DIV_OP;
      req_wd <= 1'b0;
      req_dst_reg <= '0;
      req_reorder_buffer_idx <= '0;
      req_instr_mask <= '0;
      quotient <= '0;
      remainder <= '0;
      divisor <= '0;
      cycles_left <= '0;
      quotient_negative <= 1'b0;
      remainder_negative <= 1'b0;
    end else begin
      if (pipeline_ctrl_i.valid && completion_flushed) begin
        completion_packet_o.valid <= 1'b0;
        completion_packet <= '0;
      end else if (completion_packet_o.valid && completion_packet_o.consume)
        completion_packet_o.valid <= 1'b0;

      if (busy_flushed) begin
        cycles_left <= '0;
      end else if (pipeline_ctrl_i.valid) begin
        req_instr_mask <= core_backend_pkg::ctrl_apply_mask(pipeline_ctrl, req_instr_mask);
        completion_packet.instr_mask <= core_backend_pkg::ctrl_apply_mask(
            pipeline_ctrl, completion_packet.instr_mask
        );
      end

      if (exec_packet_i.consume && exec_packet_i.valid && !exec_flushed) begin
        req_div_op <= exec_packet.instr.div_op;
        req_wd <= exec_packet.instr.wd;
        req_dst_reg <= exec_packet.dst_reg;
        req_reorder_buffer_idx <= exec_packet.reorder_buffer_idx;
        req_instr_mask <= pipeline_ctrl_i.valid ?
            core_backend_pkg::ctrl_apply_mask(pipeline_ctrl, exec_packet.instr_mask) :
            exec_packet.instr_mask;
        quotient_negative <= op1_negative ^ op2_negative;
        remainder_negative <= op1_negative;
        quotient <= abs_op1;
        remainder <= '0;
        divisor <= abs_op2;
        completion_packet <= '0;
        completion_packet_o.valid <= 1'b0;

        if (divide_by_zero || signed_overflow) begin
          quotient <= special_quotient;
          remainder <= special_remainder;
          completion_packet_o.valid <= 1'b1;
          completion_packet <= '{
              dst_reg: exec_packet.dst_reg,
              dst_data: special_result,
              reorder_buffer_idx: exec_packet.reorder_buffer_idx,
              instr_mask: pipeline_ctrl_i.valid ?
                  core_backend_pkg::ctrl_apply_mask(pipeline_ctrl, exec_packet.instr_mask) :
                  exec_packet.instr_mask
          };
        end else begin
          cycles_left <= 7'd64;
        end
      end else if (busy) begin
        quotient <= next_quotient;
        remainder <= next_remainder;
        cycles_left <= cycles_left - 1'b1;

        if (cycles_left == 7'd1) begin
          completion_packet_o.valid <= 1'b1;
          completion_packet <= '{
              dst_reg: req_dst_reg,
              dst_data: res,
              reorder_buffer_idx: req_reorder_buffer_idx,
              instr_mask: req_instr_mask
          };
        end
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("div", $sformatf(
                           "rst=%0b valid=%0b ack=%0b ready=%0b cp_ack=%0b busy=%0b cycles_left=%0d op1=%016h op2=%016h div0=%0b ovf=%0b quot=%016h rem=%016h res=%016h dst_wen=%0b dst=%0d rob=%0d instr_mask=%0h req_mask=%0h completion_valid=%0b completion_rob=%0d completion_dst_wen=%0b completion_dst=%0d completion_data=%016h completion_mask=%0h ctrl_valid=%0b ctrl_consume=%0b ctrl_type=%0d ctrl_mask=%0h exec_flushed=%0b busy_flushed=%0b completion_flushed=%0b\n",
                           rst_i,
                           exec_packet_i.valid,
                           exec_packet_i.consume,
                           completion_packet_o.valid,
                           completion_packet_o.consume,
                           busy,
                           cycles_left,
                           op1,
                           op2,
                           divide_by_zero,
                           signed_overflow,
                           quotient,
                           remainder,
                           res,
                           exec_packet.dst_reg.wen,
                           exec_packet.dst_reg.rd,
                           exec_packet.reorder_buffer_idx,
                           exec_packet.instr_mask,
                           req_instr_mask,
                           completion_packet_o.valid,
                           completion_packet.reorder_buffer_idx,
                           completion_packet.dst_reg.wen,
                           completion_packet.dst_reg.rd,
                           completion_packet.dst_data,
                           completion_packet.instr_mask,
                           pipeline_ctrl_i.valid,
                           pipeline_ctrl_i.consume,
                           pipeline_ctrl.ctrl_type,
                           pipeline_ctrl.spec_mask,
                           exec_flushed,
                           busy_flushed,
                           completion_flushed
                           ));
  end

endmodule

`endif
