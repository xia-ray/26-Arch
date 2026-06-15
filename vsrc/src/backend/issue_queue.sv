`ifndef BACKEND_ISSUE_QUEUE_SV
`define BACKEND_ISSUE_QUEUE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

`include "src/backend/issue_queue_storage.sv"
`include "src/backend/issue_queue_wakeup.sv"
`include "src/backend/issue_queue_select.sv"

module issue_queue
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
    input logic clk_i,
    input logic rst_i,
    uni_com.dst pipeline_ctrl_i,
    uni_com.src pipeline_ctrl_o,
    sig_com.dst preg_status_i,
    uni_com.dst preg_wreq_i,
    sig_com.dst lsq_status_i,
    sig_com.dst reorder_buffer_head_i,
    sig_com.dst issue_packet_available_i,
    uni_com.dst regist_i,
    sig_com.src regist_available_o,
    sig_com.src entries_o,
    uni_com.src issue_packet_o,
    sig_com.dst alu_available_i[ALU_CNT - 1 : 0],
    sig_com.dst mul_available_i[MUL_CNT - 1 : 0],
    sig_com.dst div_available_i[DIV_CNT - 1 : 0],
    sig_com.dst bru_available_i[BRU_CNT - 1 : 0],
    sig_com.dst lsu_available_i[LSU_CNT - 1 : 0]
);

  issue_packet_t new_packet_with_ready;
  issue_packet_t new_packet;
  core_backend_pkg::ctrl_t pipeline_ctrl;
  core_backend_pkg::preg_status_t preg_status;
  core_backend_pkg::preg_wreq_t preg_wreq;
  logic full;
  sig_com #(.DataT(logic)) full_com ();
  sig_com #(.DataT(issue_queue_entry_t[ISSUE_QUEUE_SIZE-1 : 0])) entries_com ();
  sig_com #(.DataT(logic [ISSUE_QUEUE_SIZE-1 : 0])) wakeup_rs1_com ();
  sig_com #(.DataT(logic [ISSUE_QUEUE_SIZE-1 : 0])) wakeup_rs2_com ();
  sig_com #(.DataT(logic [ISSUE_QUEUE_SIZE-1 : 0])) select_com ();
  logic [63:0] regist_cnt_q;
  logic [63:0] regist_stall_cnt_q;
  logic [63:0] issue_cnt_q;
  logic [63:0] issue_stall_cnt_q;

  assign new_packet = issue_packet_t'(regist_i.data);
  assign pipeline_ctrl = core_backend_pkg::ctrl_t'(pipeline_ctrl_i.data);
  assign preg_status = core_backend_pkg::preg_status_t'(preg_status_i.data);
  assign preg_wreq = core_backend_pkg::preg_wreq_t'(preg_wreq_i.data);
  assign regist_available_o.data = !full;
  assign regist_i.consume = regist_i.valid && regist_available_o.data;
  assign preg_wreq_i.consume = preg_wreq_i.valid;
  assign full = full_com.data;
  assign pipeline_ctrl_o.valid = pipeline_ctrl_i.valid;
  assign pipeline_ctrl_o.data = pipeline_ctrl;
  assign pipeline_ctrl_i.consume = pipeline_ctrl_o.consume;
  assign entries_o.data = entries_com.data;

  function automatic logic preg_ready_with_wb(input core_backend_pkg::preg_addr_t preg);
    return preg_status[preg].valid || (preg_wreq_i.valid && preg_wreq.en && preg_wreq.rd == preg);
  endfunction

  always_comb begin : new_packet_ready_driver
    new_packet_with_ready = new_packet;
    new_packet_with_ready.rs1_ready = preg_ready_with_wb(new_packet.reg_path.src.rs1);
    new_packet_with_ready.rs2_ready = !new_packet.reg_path.src.use_rs2 ||
        preg_ready_with_wb(new_packet.reg_path.src.rs2);
  end

  uni_com #(.DataT(issue_packet_t)) storage_regist_com ();
  assign storage_regist_com.valid = regist_i.valid && regist_i.consume;
  assign storage_regist_com.data  = new_packet_with_ready;

  issue_queue_storage issue_queue_storage_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .pipeline_ctrl_valid_i(pipeline_ctrl_i.valid),
      .pipeline_ctrl_i(pipeline_ctrl),
      .full_o(full_com),
      .entries_o(entries_com),
      .regist_i(storage_regist_com),
      .wakeup_rs1_i(wakeup_rs1_com),
      .wakeup_rs2_i(wakeup_rs2_com),
      .lsq_status_i(lsq_status_i),
      .select_i(select_com)
  );

  issue_queue_wakeup issue_queue_wakeup_i (
      .entries_i(entries_com),
      .preg_wreq_i(preg_wreq_i),
      .wakeup_rs1_o(wakeup_rs1_com),
      .wakeup_rs2_o(wakeup_rs2_com)
  );

  issue_queue_select issue_queue_select_i (
      .entries_i(entries_com),
      .pipeline_ctrl_valid_i(pipeline_ctrl_i.valid),
      .pipeline_ctrl_i(pipeline_ctrl),
      .reorder_buffer_head_i(reorder_buffer_head_i),
      .issue_packet_available_i(issue_packet_available_i),
      .select_o(select_com),
      .issue_packet_o(issue_packet_o),
      .alu_available_i(alu_available_i),
      .mul_available_i(mul_available_i),
      .div_available_i(div_available_i),
      .bru_available_i(bru_available_i),
      .lsu_available_i(lsu_available_i)
  );

  always_ff @(posedge clk_i) begin : perf_counter_driver
    if (rst_i) begin
      regist_cnt_q <= '0;
      regist_stall_cnt_q <= '0;
      issue_cnt_q <= '0;
      issue_stall_cnt_q <= '0;
    end else begin
      if (regist_i.valid && regist_i.consume) begin
        regist_cnt_q <= regist_cnt_q + 64'd1;
      end else if (regist_i.valid) begin
        regist_stall_cnt_q <= regist_stall_cnt_q + 64'd1;
      end

      if (issue_packet_o.valid && issue_packet_o.consume) begin
        issue_cnt_q <= issue_cnt_q + 64'd1;
      end else if (issue_packet_o.valid) begin
        issue_stall_cnt_q <= issue_stall_cnt_q + 64'd1;
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("issue_queue", $sformatf(
                           "rst=%0b full=%0b regist_valid=%0b regist_consume=%0b regist_available=%0b new_rob=%0d new_type=%0d new_mask=%0h issue_valid=%0b issue_consume=%0b ctrl_valid=%0b ctrl_consume=%0b ctrl_type=%0d ctrl_mask=%0h preg_wreq_valid=%0b preg_wreq_en=%0b preg_wreq_rd=%0d\n",
                           rst_i,
                           full,
                           regist_i.valid,
                           regist_i.consume,
                           regist_available_o.data,
                           new_packet.reorder_buffer_idx,
                           new_packet.instr.instr_type,
                           new_packet.instr_mask,
                           issue_packet_o.valid,
                           issue_packet_o.consume,
                           pipeline_ctrl_i.valid,
                           pipeline_ctrl_i.consume,
                           pipeline_ctrl.ctrl_type,
                           pipeline_ctrl.spec_mask,
                           preg_wreq_i.valid,
                           preg_wreq.en,
                           preg_wreq.rd
                           ));
    core_log_pkg::perf_log("issue_queue", $sformatf(
                           "regist=%0d regist_stall=%0d issue=%0d issue_stall=%0d full=%0b regist_valid=%0b issue_valid=%0b issue_consume=%0b ctrl_valid=%0b\n",
                           regist_cnt_q,
                           regist_stall_cnt_q,
                           issue_cnt_q,
                           issue_stall_cnt_q,
                           full,
                           regist_i.valid,
                           issue_packet_o.valid,
                           issue_packet_o.consume,
                           pipeline_ctrl_i.valid
                           ));
  end

endmodule

`endif
