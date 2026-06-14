`ifndef BACKEND_EXEC_BUFFER_SV
`define BACKEND_EXEC_BUFFER_SV

`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

module exec_buffer
  import core_backend_pkg::alu_exec_packet_t;
#(
    parameter type exec_packet_t = alu_exec_packet_t
) (
    input logic clk_i,
    input logic rst_i,

    uni_com.dst pipeline_ctrl_i,
    uni_com.src pipeline_ctrl_o,
    sig_com.src available_o,
    uni_com.dst packet_in_i,
    uni_com.src packet_out_o
);

  logic filled;
  exec_packet_t packet_in;
  exec_packet_t packet_out;
  exec_packet_t packet_out_reg;
  core_backend_pkg::ctrl_t pipeline_ctrl;
  logic packet_out_flushed;
  logic packet_in_flushed;

  assign packet_in = exec_packet_t'(packet_in_i.data);
  assign pipeline_ctrl = core_backend_pkg::ctrl_t'(pipeline_ctrl_i.data);
  assign packet_in_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, packet_in.instr_mask);
  assign packet_out = filled ? packet_out_reg : packet_in;
  assign packet_out_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, packet_out.instr_mask);
  assign pipeline_ctrl_o.valid = pipeline_ctrl_i.valid;
  assign pipeline_ctrl_o.data = pipeline_ctrl;
  assign pipeline_ctrl_i.consume = pipeline_ctrl_o.consume;
  assign available_o.data = !filled | packet_out_o.consume;
  assign packet_in_i.consume = packet_in_i.valid && available_o.data;
  assign packet_out_o.valid = filled || (packet_in_i.valid && !packet_in_flushed);
  assign packet_out_o.data = packet_out;

  always_ff @(posedge clk_i) begin : latch_logic
    if (rst_i) begin
      filled <= 1'b0;
    end else begin
      if (pipeline_ctrl_i.valid && filled) begin
        if (core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, packet_out_reg.instr_mask)) begin
          filled <= 1'b0;
        end else begin
          packet_out_reg.instr_mask <= core_backend_pkg::ctrl_apply_mask(
              pipeline_ctrl, packet_out_reg.instr_mask
          );
        end
      end

      if (filled) begin
        if (packet_out_o.consume) begin
          if (packet_in_i.valid && !packet_in_flushed) packet_out_reg <= packet_in;
          else filled <= 1'b0;
        end
      end else begin
        if (packet_in_i.valid && !packet_in_flushed && !packet_out_o.consume) begin
          packet_out_reg <= packet_in;
          filled <= 1'b1;
        end
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("exec_buffer", $sformatf(
                           "rst=%0b filled=%0b available=%0b in_valid=%0b in_consume=%0b out_valid=%0b out_consume=%0b in_rob=%0d out_rob=%0d in_mask=%0h out_mask=%0h ctrl_valid=%0b ctrl_consume=%0b ctrl_type=%0d ctrl_mask=%0h in_flushed=%0b out_flushed=%0b\n",
                           rst_i,
                           filled,
                           available_o.data,
                           packet_in_i.valid,
                           packet_in_i.consume,
                           packet_out_o.valid,
                           packet_out_o.consume,
                           packet_in.reorder_buffer_idx,
                           packet_out.reorder_buffer_idx,
                           packet_in.instr_mask,
                           packet_out.instr_mask,
                           pipeline_ctrl_i.valid,
                           pipeline_ctrl_i.consume,
                           pipeline_ctrl.ctrl_type,
                           pipeline_ctrl.spec_mask,
                           packet_in_flushed,
                           packet_out_flushed
                           ));
  end

endmodule

`endif
