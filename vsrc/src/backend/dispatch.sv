`ifndef BACKEND_DISPATCH_SV
`define BACKEND_DISPATCH_SV

`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"
`include "src/pipeline_com.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

module dispatch
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::rat_dispatch_resp_t;
  import core_backend_pkg::spec_tag_t;
  import core_backend_pkg::ctrl_t;
  import core_backend_pkg::rob_regist_req_t;
  import core_backend_pkg::rob_regist_resp_t;
  import core_backend_pkg::lsq_regist_req_t;
  import core_backend_pkg::lsq_regist_resp_t;
  import core_backend_pkg::CTRL_FLUSH;
(
    input logic clk_i,
    input logic rst_i,
    pipeline_com.dst instr_packet_i,
    bi_com.req rat_dispatch_o,
    bi_com.req spec_step_o,
    sig_com.dst curr_spec_tag_i,
    uni_com.dst pipeline_ctrl_i,
    bi_com.req rob_regist_o,
    bi_com.req lsq_regist_o,
    uni_com.src preg_alloc_o,
    uni_com.src issue_packet_o,
    sig_com.dst issue_regist_available_i,
    output logic busy_o
);

  core_common_pkg::instr_packet_t instr_packet;
  rat_dispatch_resp_t rat_dispatch_resp;
  spec_tag_t curr_spec_tag;
  core_backend_pkg::spec_mask_t step_spec_mask;
  ctrl_t pipeline_ctrl;
  rob_regist_resp_t rob_regist_resp;
  lsq_regist_resp_t lsq_regist_resp;
  core_backend_pkg::preg_path_t dispatch_preg_path;
  core_backend_pkg::preg_dst_t dispatch_stale_preg_dst;
  issue_packet_t issue_packet;
  rob_regist_req_t rob_regist_req;
  lsq_regist_req_t lsq_regist_req;
  logic dispatch_ready;
  logic dispatch_valid;
  logic is_ls;
  logic is_br;
  logic [63:0] dispatch_cnt_q;
  logic [63:0] stall_cnt_q;

  assign instr_packet = core_common_pkg::instr_packet_t'(instr_packet_i.data);
  assign rat_dispatch_resp = rat_dispatch_resp_t'(rat_dispatch_o.resp_data);
  assign curr_spec_tag = spec_tag_t'(curr_spec_tag_i.data);
  assign step_spec_mask = core_backend_pkg::spec_mask_t'(spec_step_o.resp_data);
  assign pipeline_ctrl = ctrl_t'(pipeline_ctrl_i.data);
  assign rob_regist_resp = rob_regist_resp_t'(rob_regist_o.resp_data);
  assign lsq_regist_resp = lsq_regist_resp_t'(lsq_regist_o.resp_data);
  assign dispatch_preg_path = rat_dispatch_resp.preg_path;
  assign dispatch_stale_preg_dst = rat_dispatch_resp.stale_preg_dst;
  assign is_ls = instr_packet.generic_instr.instr_type == core_common_pkg::INSTR_LS;
  assign is_br = instr_packet.generic_instr.instr_type == core_common_pkg::INSTR_BR;
  assign dispatch_ready = rat_dispatch_o.accept && rob_regist_o.accept &&
      issue_regist_available_i.data && (!is_ls || lsq_regist_o.accept) &&
      (!is_br || spec_step_o.accept) && !pipeline_ctrl_i.valid;
  assign dispatch_valid = instr_packet_i.consume;
  assign busy_o = !dispatch_ready;

  assign instr_packet_i.consume = instr_packet_i.valid && dispatch_ready;
  assign instr_packet_i.ctrl = pipeline_ctrl_i.valid;
  assign instr_packet_i.ctrl_data = pipeline_ctrl.br_packet;
  assign pipeline_ctrl_i.consume = pipeline_ctrl_i.valid;

  assign rat_dispatch_o.valid = dispatch_valid;
  assign rat_dispatch_o.req_data = instr_packet.reg_path;
  assign spec_step_o.valid = dispatch_valid && is_br;
  assign spec_step_o.req_data = '0;

  assign issue_packet = '{
          reg_path: dispatch_preg_path,
          rs1_ready: 1'b0,
          rs2_ready: 1'b0,
          ls_possible_hazard: is_ls,
          instr: instr_packet.generic_instr,
          pc: instr_packet.pc,
          reorder_buffer_idx: rob_regist_resp.idx,
          lsq_idx: lsq_regist_resp.idx,
          instr_mask: curr_spec_tag.mask,
          spec_mask: is_br ? step_spec_mask : '0
      };

  assign rob_regist_req = '{
          instr_word: instr_packet.instr_word,
          pc: instr_packet.pc,
          creg_dst: instr_packet.reg_path.dst,
          preg_dst: dispatch_preg_path.dst,
          stale_preg_dst: dispatch_stale_preg_dst,
          is_ls: is_ls
      };
  assign rob_regist_o.valid = dispatch_valid;
  assign rob_regist_o.req_data = rob_regist_req;

  assign lsq_regist_req = '{
          instr: instr_packet.generic_instr.instr.ls_instr,
          rob_idx: rob_regist_resp.idx
      };
  assign lsq_regist_o.valid = dispatch_valid && is_ls;
  assign lsq_regist_o.req_data = lsq_regist_req;

  assign preg_alloc_o.valid = dispatch_valid && dispatch_preg_path.dst.wen;
  assign preg_alloc_o.data = dispatch_preg_path.dst;

  assign issue_packet_o.valid = dispatch_valid;
  assign issue_packet_o.data = issue_packet;

  always_ff @(posedge clk_i) begin : perf_counter_driver
    if (rst_i) begin
      dispatch_cnt_q <= '0;
      stall_cnt_q <= '0;
    end else begin
      if (instr_packet_i.valid && instr_packet_i.consume) begin
        dispatch_cnt_q <= dispatch_cnt_q + 64'd1;
      end else if (instr_packet_i.valid) begin
        stall_cnt_q <= stall_cnt_q + 64'd1;
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("dispatch", $sformatf(
                           "rst=%0b valid=%0b consume=%0b ready=%0b busy=%0b type=%0d pc=%016h instr=%08h rob=%0d lsq=%0d is_ls=%0b is_br=%0b instr_mask=%0h spec_mask=%0h step_accept=%0b ctrl_valid=%0b ctrl_type=%0d ctrl_mask=%0h ctrl_target=%016h rat_accept=%0b rob_accept=%0b lsq_accept=%0b issue_available=%0b\n",
                           rst_i,
                           instr_packet_i.valid,
                           instr_packet_i.consume,
                           dispatch_ready,
                           busy_o,
                           instr_packet.generic_instr.instr_type,
                           instr_packet.pc,
                           instr_packet.instr_word,
                           rob_regist_resp.idx,
                           lsq_regist_resp.idx,
                           is_ls,
                           is_br,
                           curr_spec_tag.mask,
                           is_br ? step_spec_mask : '0,
                           spec_step_o.accept,
                           pipeline_ctrl_i.valid,
                           pipeline_ctrl.ctrl_type,
                           pipeline_ctrl.spec_mask,
                           pipeline_ctrl.br_packet.target,
                           rat_dispatch_o.accept,
                           rob_regist_o.accept,
                           lsq_regist_o.accept,
                           issue_regist_available_i.data
                           ));
    core_log_pkg::perf_log("dispatch", $sformatf(
                           "dispatch=%0d stall=%0d valid=%0b ready=%0b rat_accept=%0b rob_accept=%0b lsq_accept=%0b issue_available=%0b ctrl_valid=%0b\n",
                           dispatch_cnt_q,
                           stall_cnt_q,
                           instr_packet_i.valid,
                           dispatch_ready,
                           rat_dispatch_o.accept,
                           rob_regist_o.accept,
                           lsq_regist_o.accept,
                           issue_regist_available_i.data,
                           pipeline_ctrl_i.valid
                           ));
  end

endmodule

`endif
