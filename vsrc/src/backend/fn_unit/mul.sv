`ifndef BACKEND_FN_UNIT_MUL_SV
`define BACKEND_FN_UNIT_MUL_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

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
    input logic valid_i,
    output logic ack_o,
    input mul_exec_packet_t exec_packet_i,
    input logic completion_packet_ack_i,
    output logic ready_o,
    output completion_packet_t completion_packet_o
);

  mul_op_e req_mul_op;
  logic req_wd;
  preg_dst_t req_dst_reg;
  reorder_buffer_idx_t req_reorder_buffer_idx;
  common::word_t op1, op2, res;
  common::word_t lhs_value, rhs_value, lhs_mag, rhs_mag;
  logic lhs_negative, rhs_negative;
  logic [2 * XLEN - 1 : 0] multiplicand, accumulator, product;
  logic [2 * XLEN - 1 : 0] partial_sum, signed_product;
  common::word_t multiplier;
  logic [6:0] cycles_left;
  logic busy, product_negative;

  assign busy = cycles_left != '0;
  assign ack_o = !busy && (!ready_o || completion_packet_ack_i);
  assign partial_sum = accumulator + (multiplier[0] ? multiplicand : '0);
  assign signed_product = product_negative ? -partial_sum : partial_sum;

  always_comb begin : operand_driver
    lhs_value = exec_packet_i.instr.wd ?
        (exec_packet_i.instr.lhs_sgn ? XLEN'($signed(exec_packet_i.src_data.data1[31:0])) :
         {32'b0, exec_packet_i.src_data.data1[31:0]}) : exec_packet_i.src_data.data1;
    rhs_value = exec_packet_i.instr.wd ?
        (exec_packet_i.instr.rhs_sgn ? XLEN'($signed(exec_packet_i.src_data.data2[31:0])) :
         {32'b0, exec_packet_i.src_data.data2[31:0]}) : exec_packet_i.src_data.data2;
    lhs_negative = exec_packet_i.instr.lhs_sgn && (
    exec_packet_i.instr.wd ? exec_packet_i.src_data.data1[31] :
                           exec_packet_i.src_data.data1[XLEN - 1]);
    rhs_negative = exec_packet_i.instr.rhs_sgn && (
    exec_packet_i.instr.wd ? exec_packet_i.src_data.data2[31] :
                           exec_packet_i.src_data.data2[XLEN - 1]);
    lhs_mag = lhs_negative ? -lhs_value : lhs_value;
    rhs_mag = rhs_negative ? -rhs_value : rhs_value;
  end

  always_ff @(posedge clk_i) begin : shift_multiplier
    if (rst_i) begin
      ready_o <= 1'b0;
      completion_packet_o <= '0;
      req_mul_op <= MUL_LOW;
      req_wd <= 1'b0;
      req_dst_reg <= '0;
      req_reorder_buffer_idx <= '0;
      op1 <= '0;
      op2 <= '0;
      multiplier <= '0;
      multiplicand <= '0;
      accumulator <= '0;
      product <= '0;
      cycles_left <= '0;
      product_negative <= 1'b0;
    end else begin
      if (ready_o && completion_packet_ack_i) ready_o <= 1'b0;

      if (ack_o && valid_i) begin
        op1 <= lhs_value;
        op2 <= rhs_value;
        multiplier <= lhs_mag;
        multiplicand <= {XLEN'(0), rhs_mag};
        accumulator <= '0;
        product <= '0;
        cycles_left <= 7'd64;
        product_negative <= lhs_negative ^ rhs_negative;
        req_mul_op <= exec_packet_i.instr.mul_op;
        req_wd <= exec_packet_i.instr.wd;
        req_dst_reg <= exec_packet_i.dst_reg;
        req_reorder_buffer_idx <= exec_packet_i.reorder_buffer_idx;
        completion_packet_o <= '0;
        ready_o <= 1'b0;
      end else if (busy) begin
        accumulator  <= partial_sum;
        multiplier   <= multiplier >> 1;
        multiplicand <= multiplicand << 1;
        cycles_left  <= cycles_left - 1'b1;

        if (cycles_left == 7'd1) begin
          product <= signed_product;
          ready_o <= 1'b1;
          completion_packet_o <= '{
              dst_reg: req_dst_reg,
              dst_data:
              req_wd
              ?
              XLEN'($signed(signed_product[31:0]))
              : (
              req_mul_op == MUL_LOW ? signed_product[XLEN-1 : 0] : signed_product[2*XLEN-1 : XLEN]
              ),
              reorder_buffer_idx: req_reorder_buffer_idx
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
                           "rst_i=%0b valid_i=%0b ack_o=%0b ready_o=%0b cp_ack=%0b busy=%0b cycles_left=%0d op1=%016h op2=%016h product=%032h res=%016h dst_wen=%0b dst=%0d rob=%0d completion_valid=%0b completion_rob=%0d completion_dst_wen=%0b completion_dst=%0d completion_data=%016h\n",
                           rst_i,
                           valid_i,
                           ack_o,
                           ready_o,
                           completion_packet_ack_i,
                           busy,
                           cycles_left,
                           op1,
                           op2,
                           product,
                           res,
                           exec_packet_i.dst_reg.wen,
                           exec_packet_i.dst_reg.rd,
                           exec_packet_i.reorder_buffer_idx,
                           ready_o,
                           completion_packet_o.reorder_buffer_idx,
                           completion_packet_o.dst_reg.wen,
                           completion_packet_o.dst_reg.rd,
                           completion_packet_o.dst_data
                           ));
  end

endmodule

`endif
