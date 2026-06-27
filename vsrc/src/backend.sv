`ifndef BACKEND_SV
`define BACKEND_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/interface.sv"
`include "src/backend/interface.sv"
`include "src/backend/dispatch.sv"
`include "src/backend/reg_alias_table.sv"
`include "src/backend/reorder_buffer.sv"
`include "src/backend/issue_queue_wakeup.sv"
`include "src/backend/issue_queue_select.sv"
`include "src/backend/issue_queue.sv"
`include "src/backend/preg_file.sv"
`include "src/backend/reg_read.sv"
`include "src/backend/exec_buffer.sv"
`include "src/backend/load_store_queue.sv"
`include "src/backend/spec_ctrl.sv"
`include "src/backend/bypass.sv"
`include "src/backend/fn_unit/addr_gen.sv"
`include "src/backend/fn_unit/alu.sv"
`include "src/backend/fn_unit/mul.sv"
`include "src/backend/fn_unit/div.sv"
`include "src/backend/fn_unit/lsu.sv"
`include "src/backend/fn_unit/bru.sv"
`include "src/backend/completion_buffer.sv"
`include "src/backend/write_back.sv"
`include "src/backend/commit.sv"
`include "src/backend/creg_file.sv"
`include "src/backend/dcache.sv"
`endif

module backend
  import core_conf_pkg::ISSUE_WIDTH;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::LSQ_SIZE;
  import core_backend_pkg::alu_exec_packet_t;
  import core_backend_pkg::mul_exec_packet_t;
  import core_backend_pkg::div_exec_packet_t;
  import core_backend_pkg::bru_exec_packet_t;
  import core_backend_pkg::addr_gen_exec_packet_t;
  import core_backend_pkg::bypass_emit_t;
(
    input logic clk, rst,
    dbus.req dbus_o,
    frontend_backend_reg.dst instr_packet_i,
    br_pred_update.emit br_pred_update_o
);

  dispatch_iq_reg dispatch_iq_io();
  iq_rr_reg iq_rr_io();
  rr_addr_gen_reg rr_addr_gen_io();
  rr_addr_gen_reg rr_addr_gen_buffered_io();
  lsq_lsu_reg lsq_lsu_io();
  rr_alu_reg rr_alu_io();
  rr_alu_reg rr_alu_buffered_io();
  rr_mul_reg rr_mul_io();
  rr_mul_reg rr_mul_buffered_io();
  rr_div_reg rr_div_io();
  rr_div_reg rr_div_buffered_io();
  rr_bru_reg rr_bru_io();
  rr_bru_reg rr_bru_buffered_io();
  fu_completion_reg alu_completion_io();
  fu_completion_reg mul_completion_io();
  fu_completion_reg div_completion_io();
  fu_completion_reg bru_completion_io();
  fu_completion_reg lsu_completion_io();
  completion_wb_reg completion_wb_io();

  rat_dispatch rat_dispatch_io();
  rob_dispatch rob_dispatch_io();
  lsq_dispatch lsq_dispatch_io();
  spec_step spec_step_io();
  br_exec br_exec_io();
  pipeline_ctrl pipeline_ctrl_io();
  rat_recover rat_recover_io();
  lsq_recover lsq_recover_io();
  rat_free rat_free_io();
  prf_alloc prf_alloc_io();
  prf_free prf_free_io();
  prf_write prf_write_io();
  prf_read prf_read_io();
  prf_addr_read addr_prf_read_io();
  rob_complete rob_complete_io();
  rob_cmt rob_cmt_io();
  rob_recover rob_recover_io();
  lsq_cmt lsq_cmt_io();
  lsq_addr_update lsq_addr_update_io();
  lsq_data_update lsq_data_update_io();
  lsq_fwd lsq_fwd_io();
  crf_write crf_write_io();
  dcache_rbus dcache_read_io();
  dcache_wbus dcache_write_io();

  core_backend_pkg::spec_tag_t curr_spec_tag;
  core_backend_pkg::rat_state_t rat_state;
  core_backend_pkg::rob_ptr_t rob_head_ptr;
  core_backend_pkg::rob_ptr_t rob_tail_ptr;
  core_backend_pkg::lsq_ptr_t lsq_tail_ptr;
  core_backend_pkg::preg_status_t preg_status;
  core_backend_pkg::bypass_status_t bypass_status;
  logic alu_available[ALU_CNT - 1 : 0];
  logic mul_available[MUL_CNT - 1 : 0];
  logic div_available[DIV_CNT - 1 : 0];
  logic bru_available[BRU_CNT - 1 : 0];
  logic addr_gen_available[LSU_CNT - 1 : 0];
  logic alu_bypass_valid[ALU_CNT - 1 : 0];
  logic mul_bypass_valid[MUL_CNT - 1 : 0];
  logic div_bypass_valid[DIV_CNT - 1 : 0];
  logic bru_bypass_valid[BRU_CNT - 1 : 0];
  logic lsu_bypass_valid[LSU_CNT - 1 : 0];
  bypass_emit_t alu_bypass[ALU_CNT - 1 : 0];
  bypass_emit_t mul_bypass[MUL_CNT - 1 : 0];
  bypass_emit_t div_bypass[DIV_CNT - 1 : 0];
  bypass_emit_t bru_bypass[BRU_CNT - 1 : 0];
  bypass_emit_t lsu_bypass[LSU_CNT - 1 : 0];

`ifndef SYNTHESIS
  longint unsigned perf_cycle_cnt;
  longint unsigned perf_alu_busy_cycles;
  longint unsigned perf_mul_busy_cycles;
  longint unsigned perf_div_busy_cycles;
  longint unsigned perf_bru_busy_cycles;
  longint unsigned perf_lsu_busy_cycles;
`endif

  assign br_pred_update_o.valid = pipeline_ctrl_io.valid;
  assign br_pred_update_o.br_packet = pipeline_ctrl_io.ctrl.br_packet;
  assign addr_prf_read_io.rs1 = '0;
  assign addr_prf_read_io.rs2 = '0;

  dispatch dispatch_i (
    .clk(clk),
    .rst(rst),
    .instr_packet_i(instr_packet_i),
    .issue_packet_o(dispatch_iq_io),
    .rob_dispatch_io(rob_dispatch_io),
    .rat_dispatch_io(rat_dispatch_io),
    .lsq_dispatch_io(lsq_dispatch_io),
    .curr_spec_tag_o(curr_spec_tag),
    .step_io(spec_step_io)
  );

  reg_alias_table reg_alias_table_i (
    .clk(clk),
    .rst(rst),
    .dispatch_i(rat_dispatch_io),
    .prf_alloc_o(prf_alloc_io),
    .free_preg_dst_i(rat_free_io),
    .state_o(rat_state),
    .recover_i(rat_recover_io)
  );

  reorder_buffer reorder_buffer_i (
    .clk(clk),
    .rst(rst),
    .dispatch_resp_io(rob_dispatch_io),
    .head_ptr(rob_head_ptr),
    .tail_ptr(rob_tail_ptr),
    .pipeline_ctrl_i(pipeline_ctrl_io),
    .recover_i(rob_recover_io),
    .complete_i(rob_complete_io),
    .cmt_resp_io(rob_cmt_io)
  );

  load_store_queue load_store_queue_i (
    .clk(clk),
    .rst(rst),
    .dispatch_i(lsq_dispatch_io),
    .tail_ptr(lsq_tail_ptr),
    .addr_update_i(lsq_addr_update_io),
    .data_update_i(lsq_data_update_io),
    .lsu_packet_o(lsq_lsu_io),
    .fwd_i(lsq_fwd_io),
    .cmt_resp_io(lsq_cmt_io),
    .pipeline_ctrl_i(pipeline_ctrl_io),
    .recover_i(lsq_recover_io)
  );

  issue_queue issue_queue_i (
    .clk(clk),
    .rst(rst),
    .dispatch_i(dispatch_iq_io),
    .rr_packet_o(iq_rr_io),
    .preg_status_i(preg_status),
    .preg_wreq_i(prf_write_io),
    .bypass_status_i(bypass_status),
    .alu_available_i(alu_available),
    .mul_available_i(mul_available),
    .div_available_i(div_available),
    .bru_available_i(bru_available),
    .addr_gen_available_i(addr_gen_available)
  );

  addr_gen #(
    .AddrGenIdx(0)
  ) addr_gen_i (
    .clk(clk),
    .rst(rst),
    .exec_packet_i(rr_addr_gen_buffered_io),
    .pipeline_ctrl_i(pipeline_ctrl_io),
    .lsq_addr_update_o(lsq_addr_update_io)
  );

  preg_file preg_file_i (
    .clk(clk),
    .rst(rst),
    .status_o(preg_status),
    .read_i(prf_read_io),
    .addr_read_i(addr_prf_read_io),
    .alloc_i(prf_alloc_io),
    .write_i(prf_write_io),
    .free_i(prf_free_io)
  );

  reg_read reg_read_i (
    .clk(clk),
    .rst(rst),
    .issue_packet_i(iq_rr_io),
    .alu_exec_o(rr_alu_io),
    .mul_exec_o(rr_mul_io),
    .div_exec_o(rr_div_io),
    .bru_exec_o(rr_bru_io),
    .addr_gen_exec_o(rr_addr_gen_io),
    .bypass_status_i(bypass_status),
    .preg_read_o(prf_read_io)
  );

  exec_buffer #(
    .ExecPacketT(addr_gen_exec_packet_t)
  ) addr_gen_exec_buffer_i (
    .clk(clk),
    .rst(rst),
    .valid_i(rr_addr_gen_io.valid[0]),
    .consume_o(rr_addr_gen_io.consume[0]),
    .exec_packet_i(rr_addr_gen_io.exec_packet[0]),
    .ctrl_i(rr_addr_gen_buffered_io.ctrl[0]),
    .ctrl_data_i(rr_addr_gen_buffered_io.ctrl_data[0]),
    .valid_o(rr_addr_gen_buffered_io.valid[0]),
    .consume_i(rr_addr_gen_buffered_io.consume[0]),
    .exec_packet_o(rr_addr_gen_buffered_io.exec_packet[0]),
    .ctrl_o(rr_addr_gen_io.ctrl[0]),
    .ctrl_data_o(rr_addr_gen_io.ctrl_data[0]),
    .avail_o(addr_gen_available[0])
  );

  for (genvar i = 1; i < LSU_CNT; i++) begin : gen_unused_addr_gen_path
    assign addr_gen_available[i] = 1'b0;
    assign rr_addr_gen_io.consume[i] = 1'b0;
    assign rr_addr_gen_io.ctrl[i] = pipeline_ctrl_io.valid;
    assign rr_addr_gen_io.ctrl_data[i] = pipeline_ctrl_io.ctrl;
    assign rr_addr_gen_buffered_io.valid[i] = 1'b0;
    assign rr_addr_gen_buffered_io.exec_packet[i] = '0;
  end

  spec_ctrl spec_ctrl_i (
    .clk(clk),
    .rst(rst),
    .curr_tag_o(curr_spec_tag),
    .step_io(spec_step_io),
    .rat_state_i(rat_state),
    .rob_tail_i(rob_tail_ptr),
    .lsq_tail_i(lsq_tail_ptr),
    .br_packet_i(br_exec_io),
    .pipeline_ctrl_o(pipeline_ctrl_io),
    .recover_rob_o(rob_recover_io),
    .recover_rat_o(rat_recover_io),
    .recover_lsq_o(lsq_recover_io)
  );

  for (genvar i = 0; i < ALU_CNT; i++) begin : gen_alu_path
    exec_buffer #(
      .ExecPacketT(alu_exec_packet_t)
    ) alu_exec_buffer_i (
      .clk(clk),
      .rst(rst),
      .valid_i(rr_alu_io.valid[i]),
      .consume_o(rr_alu_io.consume[i]),
      .exec_packet_i(rr_alu_io.exec_packet[i]),
      .ctrl_i(rr_alu_buffered_io.ctrl[i]),
      .ctrl_data_i(rr_alu_buffered_io.ctrl_data[i]),
      .valid_o(rr_alu_buffered_io.valid[i]),
      .consume_i(rr_alu_buffered_io.consume[i]),
      .exec_packet_o(rr_alu_buffered_io.exec_packet[i]),
      .ctrl_o(rr_alu_io.ctrl[i]),
      .ctrl_data_o(rr_alu_io.ctrl_data[i]),
      .avail_o(alu_available[i])
    );

    alu #(
      .AluIdx(i)
    ) alu_i (
      .clk(clk),
      .rst(rst),
      .exec_packet_i(rr_alu_buffered_io),
      .completion_packet_o(alu_completion_io),
      .bypass_valid_o(alu_bypass_valid[i]),
      .bypass_o(alu_bypass[i])
    );
  end

  for (genvar i = 0; i < MUL_CNT; i++) begin : gen_mul_path
    exec_buffer #(
      .ExecPacketT(mul_exec_packet_t)
    ) mul_exec_buffer_i (
      .clk(clk),
      .rst(rst),
      .valid_i(rr_mul_io.valid[i]),
      .consume_o(rr_mul_io.consume[i]),
      .exec_packet_i(rr_mul_io.exec_packet[i]),
      .ctrl_i(rr_mul_buffered_io.ctrl[i]),
      .ctrl_data_i(rr_mul_buffered_io.ctrl_data[i]),
      .valid_o(rr_mul_buffered_io.valid[i]),
      .consume_i(rr_mul_buffered_io.consume[i]),
      .exec_packet_o(rr_mul_buffered_io.exec_packet[i]),
      .ctrl_o(rr_mul_io.ctrl[i]),
      .ctrl_data_o(rr_mul_io.ctrl_data[i]),
      .avail_o(mul_available[i])
    );

    mul #(
      .MulIdx(i)
    ) mul_i (
      .clk(clk),
      .rst(rst),
      .exec_packet_i(rr_mul_buffered_io),
      .completion_packet_o(mul_completion_io),
      .bypass_valid_o(mul_bypass_valid[i]),
      .bypass_o(mul_bypass[i])
    );
  end

  for (genvar i = 0; i < DIV_CNT; i++) begin : gen_div_path
    exec_buffer #(
      .ExecPacketT(div_exec_packet_t)
    ) div_exec_buffer_i (
      .clk(clk),
      .rst(rst),
      .valid_i(rr_div_io.valid[i]),
      .consume_o(rr_div_io.consume[i]),
      .exec_packet_i(rr_div_io.exec_packet[i]),
      .ctrl_i(rr_div_buffered_io.ctrl[i]),
      .ctrl_data_i(rr_div_buffered_io.ctrl_data[i]),
      .valid_o(rr_div_buffered_io.valid[i]),
      .consume_i(rr_div_buffered_io.consume[i]),
      .exec_packet_o(rr_div_buffered_io.exec_packet[i]),
      .ctrl_o(rr_div_io.ctrl[i]),
      .ctrl_data_o(rr_div_io.ctrl_data[i]),
      .avail_o(div_available[i])
    );

    div #(
      .DivIdx(i)
    ) div_i (
      .clk(clk),
      .rst(rst),
      .exec_packet_i(rr_div_buffered_io),
      .completion_packet_o(div_completion_io),
      .bypass_valid_o(div_bypass_valid[i]),
      .bypass_o(div_bypass[i])
    );
  end

  for (genvar i = 0; i < BRU_CNT; i++) begin : gen_bru_path
    exec_buffer #(
      .ExecPacketT(bru_exec_packet_t)
    ) bru_exec_buffer_i (
      .clk(clk),
      .rst(rst),
      .valid_i(rr_bru_io.valid[i]),
      .consume_o(rr_bru_io.consume[i]),
      .exec_packet_i(rr_bru_io.exec_packet[i]),
      .ctrl_i(rr_bru_buffered_io.ctrl[i]),
      .ctrl_data_i(rr_bru_buffered_io.ctrl_data[i]),
      .valid_o(rr_bru_buffered_io.valid[i]),
      .consume_i(rr_bru_buffered_io.consume[i]),
      .exec_packet_o(rr_bru_buffered_io.exec_packet[i]),
      .ctrl_o(rr_bru_io.ctrl[i]),
      .ctrl_data_o(rr_bru_io.ctrl_data[i]),
      .avail_o(bru_available[i])
    );

    bru #(
      .BruIdx(i)
    ) bru_i (
      .clk(clk),
      .rst(rst),
      .exec_packet_i(rr_bru_buffered_io),
      .completion_packet_o(bru_completion_io),
      .br_packet_o(br_exec_io),
      .bypass_valid_o(bru_bypass_valid[i]),
      .bypass_o(bru_bypass[i])
    );
  end

  for (genvar i = 0; i < LSU_CNT; i++) begin : gen_lsu_path
    lsu #(
      .LsuIdx(i)
    ) lsu_i (
      .clk(clk),
      .rst(rst),
      .exec_packet_i(lsq_lsu_io),
      .completion_packet_o(lsu_completion_io),
      .lsq_data_update_o(lsq_data_update_io),
      .lsq_fwd_o(lsq_fwd_io),
      .dcache_rreq_io(dcache_read_io),
      .bypass_valid_o(lsu_bypass_valid[i]),
      .bypass_o(lsu_bypass[i])
    );
  end

  completion_buffer completion_buffer_i (
    .clk(clk),
    .rst(rst),
    .alu_completion_i(alu_completion_io),
    .mul_completion_i(mul_completion_io),
    .div_completion_i(div_completion_io),
    .bru_completion_i(bru_completion_io),
    .lsu_completion_i(lsu_completion_io),
    .head_o(completion_wb_io)
  );

  bypass bypass_i (
    .clk(clk),
    .rst(rst),
    .alu_bypass_valid_i(alu_bypass_valid),
    .alu_bypass_i(alu_bypass),
    .mul_bypass_valid_i(mul_bypass_valid),
    .mul_bypass_i(mul_bypass),
    .div_bypass_valid_i(div_bypass_valid),
    .div_bypass_i(div_bypass),
    .bru_bypass_valid_i(bru_bypass_valid),
    .bru_bypass_i(bru_bypass),
    .lsu_bypass_valid_i(lsu_bypass_valid),
    .lsu_bypass_i(lsu_bypass),
    .preg_wreq_i(prf_write_io),
    .pipeline_ctrl_i(pipeline_ctrl_io),
    .status_o(bypass_status)
  );

  write_back write_back_i (
    .clk(clk),
    .rst(rst),
    .pipeline_ctrl_i(pipeline_ctrl_io),
    .completion_packet_i(completion_wb_io),
    .rob_complete_o(rob_complete_io),
    .preg_wreq_o(prf_write_io)
  );

  commit commit_i (
    .clk(clk),
    .rst(rst),
    .rob_cmt_req_io(rob_cmt_io),
    .lsq_cmt_req_io(lsq_cmt_io),
    .creg_wreq_o(crf_write_io),
    .rat_free_o(rat_free_io),
    .prf_free_o(prf_free_io),
    .dcache_wreq_io(dcache_write_io)
  );

  creg_file creg_file_i (
    .clk(clk),
    .wreq_i(crf_write_io)
  );

  dcache dcache_i (
    .clk(clk),
    .rst(rst),
    .read_i(dcache_read_io),
    .write_i(dcache_write_io),
    .dbus_o(dbus_o)
  );

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin : perf_counter_driver
    int unsigned alu_busy_cnt;
    int unsigned mul_busy_cnt;
    int unsigned div_busy_cnt;
    int unsigned bru_busy_cnt;
    int unsigned lsu_busy_cnt;

    alu_busy_cnt = 0;
    mul_busy_cnt = 0;
    div_busy_cnt = 0;
    bru_busy_cnt = 0;
    lsu_busy_cnt = 0;
    for (int i = 0; i < ALU_CNT; i++) alu_busy_cnt += int'(!alu_available[i]);
    for (int i = 0; i < MUL_CNT; i++) mul_busy_cnt += int'(!mul_available[i]);
    for (int i = 0; i < DIV_CNT; i++) div_busy_cnt += int'(!div_available[i]);
    for (int i = 0; i < BRU_CNT; i++) bru_busy_cnt += int'(!bru_available[i]);
    for (int i = 0; i < LSU_CNT; i++) lsu_busy_cnt += int'(lsq_lsu_io.valid[i] && !lsq_lsu_io.consume[i]);

    if (rst) begin
      perf_cycle_cnt <= '0;
      perf_alu_busy_cycles <= '0;
      perf_mul_busy_cycles <= '0;
      perf_div_busy_cycles <= '0;
      perf_bru_busy_cycles <= '0;
      perf_lsu_busy_cycles <= '0;
    end else begin
      perf_cycle_cnt <= perf_cycle_cnt + 1;
      perf_alu_busy_cycles <= perf_alu_busy_cycles + longint'(alu_busy_cnt);
      perf_mul_busy_cycles <= perf_mul_busy_cycles + longint'(mul_busy_cnt);
      perf_div_busy_cycles <= perf_div_busy_cycles + longint'(div_busy_cnt);
      perf_bru_busy_cycles <= perf_bru_busy_cycles + longint'(bru_busy_cnt);
      perf_lsu_busy_cycles <= perf_lsu_busy_cycles + longint'(lsu_busy_cnt);
    end
  end : perf_counter_driver
`endif

  always_ff @(posedge clk) begin
    int unsigned lsq_lsu_valid_cnt;

    lsq_lsu_valid_cnt = 0;
    for (int i = 0; i < LSU_CNT; i++) begin
      lsq_lsu_valid_cnt += int'(lsq_lsu_io.valid[i]);
    end

    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "dispatch_cnt=%0d iq_rr_cnt=%0d lsq_lsu_cnt=%0d wb_cnt=%0d commit_cnt=%0d alu_busy=%0d/%0d mul_busy=%0d/%0d div_busy=%0d/%0d bru_busy=%0d/%0d lsu_busy=%0d/%0d ctrl=%0b dbus=%0b\n",
          dispatch_iq_io.valid_cnt,
          iq_rr_io.valid_cnt,
          lsq_lsu_valid_cnt,
          completion_wb_io.valid,
          rob_cmt_io.cmt_cnt,
`ifndef SYNTHESIS
          perf_alu_busy_cycles,
          perf_cycle_cnt * longint'(ALU_CNT),
          perf_mul_busy_cycles,
          perf_cycle_cnt * longint'(MUL_CNT),
          perf_div_busy_cycles,
          perf_cycle_cnt * longint'(DIV_CNT),
          perf_bru_busy_cycles,
          perf_cycle_cnt * longint'(BRU_CNT),
          perf_lsu_busy_cycles,
          perf_cycle_cnt * longint'(LSU_CNT),
`else
          0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
`endif
          pipeline_ctrl_io.valid,
          dbus_o.valid
        )
      );
      core_log_pkg::file_log(
        "backend",
        $sformatf(
          "dispatch_cnt=%0d iq_rr_cnt=%0d rob_cmt_cnt=%0d pipe_ctrl=%0b dbus_valid=%0b dbus_addr=%016h\n",
          dispatch_iq_io.valid_cnt,
          iq_rr_io.valid_cnt,
          rob_cmt_io.cmt_cnt,
          pipeline_ctrl_io.valid,
          dbus_o.valid,
          dbus_o.addr
        )
      );
    end
  end

endmodule

`endif
