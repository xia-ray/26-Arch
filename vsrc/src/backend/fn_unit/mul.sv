`ifndef BACKEND_FN_UNIT_MUL_SV
`define BACKEND_FN_UNIT_MUL_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/uni_com.sv"

module mul
  import core_common_pkg::MUL_LOW;
  import core_common_pkg::MUL_HIGH;
  import core_common_pkg::mul_op_e;
  import core_backend_pkg::mul_exec_packet_t;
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

  mul_exec_packet_t exec_packet;
  completion_packet_t completion_packet;
  mul_op_e req_mul_op;
  logic req_wd;
  preg_dst_t req_dst_reg;
  reorder_buffer_idx_t req_reorder_buffer_idx;
  core_backend_pkg::spec_mask_t req_instr_mask;
  common::word_t op1, op2, res;
  common::word_t lhs_value, rhs_value, lhs_mag, rhs_mag;
  logic lhs_negative, rhs_negative;
  logic [2 * XLEN - 1 : 0] multiplicand, accumulator, product;
  logic [2 * XLEN - 1 : 0] partial_sum, signed_product;
  common::word_t multiplier;
  logic [6:0] cycles_left;
  logic busy, product_negative, can_update;
  core_backend_pkg::ctrl_t pipeline_ctrl;
  logic exec_flushed;
  logic busy_flushed;
  logic completion_flushed;

  assign exec_packet = mul_exec_packet_t'(exec_packet_i.data);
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
  assign partial_sum = accumulator + (multiplier[0] ? multiplicand : '0);
  assign signed_product = product_negative ? -partial_sum : partial_sum;

  always_comb begin : operand_driver
    lhs_value = exec_packet.instr.wd ?
        (exec_packet.instr.lhs_sgn ? XLEN'($signed(exec_packet.src_data.data1[31:0])) :
         {32'b0, exec_packet.src_data.data1[31:0]}) : exec_packet.src_data.data1;
    rhs_value = exec_packet.instr.wd ?
        (exec_packet.instr.rhs_sgn ? XLEN'($signed(exec_packet.src_data.data2[31:0])) :
         {32'b0, exec_packet.src_data.data2[31:0]}) : exec_packet.src_data.data2;
    lhs_negative = exec_packet.instr.lhs_sgn && (
    exec_packet.instr.wd ? exec_packet.src_data.data1[31] :
                         exec_packet.src_data.data1[XLEN - 1]);
    rhs_negative = exec_packet.instr.rhs_sgn && (
    exec_packet.instr.wd ? exec_packet.src_data.data2[31] :
                         exec_packet.src_data.data2[XLEN - 1]);
    lhs_mag = lhs_negative ? -lhs_value : lhs_value;
    rhs_mag = rhs_negative ? -rhs_value : rhs_value;
  end

  always_ff @(posedge clk_i) begin : shift_multiplier
    if (rst_i) begin
      completion_packet_o.valid <= 1'b0;
      completion_packet <= '0;
      req_mul_op <= MUL_LOW;
      req_wd <= 1'b0;
      req_dst_reg <= '0;
      req_reorder_buffer_idx <= '0;
      req_instr_mask <= '0;
      op1 <= '0;
      op2 <= '0;
      multiplier <= '0;
      multiplicand <= '0;
      accumulator <= '0;
      product <= '0;
      cycles_left <= '0;
      product_negative <= 1'b0;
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
        op1 <= lhs_value;
        op2 <= rhs_value;
        multiplier <= lhs_mag;
        multiplicand <= {XLEN'(0), rhs_mag};
        accumulator <= '0;
        product <= '0;
        cycles_left <= 7'd64;
        product_negative <= lhs_negative ^ rhs_negative;
        req_mul_op <= exec_packet.instr.mul_op;
        req_wd <= exec_packet.instr.wd;
        req_dst_reg <= exec_packet.dst_reg;
        req_reorder_buffer_idx <= exec_packet.reorder_buffer_idx;
        req_instr_mask <= pipeline_ctrl_i.valid ?
            core_backend_pkg::ctrl_apply_mask(pipeline_ctrl, exec_packet.instr_mask) :
            exec_packet.instr_mask;
        completion_packet <= '0;
        completion_packet_o.valid <= 1'b0;
      end else if (busy) begin
        accumulator  <= partial_sum;
        multiplier   <= multiplier >> 1;
        multiplicand <= multiplicand << 1;
        cycles_left  <= cycles_left - 1'b1;

        if (cycles_left == 7'd1) begin
          product <= signed_product;
          completion_packet_o.valid <= 1'b1;
          completion_packet <= '{
              dst_reg: req_dst_reg,
              dst_data:
              req_wd
              ?
              XLEN'($signed(signed_product[31:0]))
              : (
              req_mul_op == MUL_LOW ? signed_product[XLEN-1 : 0] : signed_product[2*XLEN-1 : XLEN]
              ),
              reorder_buffer_idx: req_reorder_buffer_idx,
              instr_mask: req_instr_mask
          };
        end
      end
    end
  end

  always_comb begin : res_driver
    if (req_wd) res = XLEN'($signed(product[31:0]));
    else if (req_mul_op == MUL_LOW) res = product[XLEN-1 : 0];
    else res = product[2*XLEN-1 : XLEN];
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("mul", $sformatf(
                           "rst=%0b valid=%0b ack=%0b ready=%0b cp_ack=%0b busy=%0b cycles_left=%0d op1=%016h op2=%016h product=%032h res=%016h dst_wen=%0b dst=%0d rob=%0d instr_mask=%0h req_mask=%0h completion_valid=%0b completion_rob=%0d completion_dst_wen=%0b completion_dst=%0d completion_data=%016h completion_mask=%0h ctrl_valid=%0b ctrl_consume=%0b ctrl_type=%0d ctrl_mask=%0h exec_flushed=%0b busy_flushed=%0b completion_flushed=%0b\n",
                           rst_i,
                           exec_packet_i.valid,
                           exec_packet_i.consume,
                           completion_packet_o.valid,
                           completion_packet_o.consume,
                           busy,
                           cycles_left,
                           op1,
                           op2,
                           product,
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
