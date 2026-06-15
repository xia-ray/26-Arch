`ifndef FRONTEND_BRANCH_PRED_SV
`define FRONTEND_BRANCH_PRED_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"

module branch_pred
  import core_conf_pkg::BR_PRED_BTB_LOG_SIZE;
  import core_conf_pkg::BR_PRED_BTB_SIZE;
(
    input logic clk_i,
    input logic rst_i,
    bi_com.resp pred_i
);

  typedef logic [BR_PRED_BTB_LOG_SIZE-1 : 0] btb_idx_t;

  core_frontend_pkg::br_pred_req_t  pred_req;
  core_frontend_pkg::br_pred_resp_t pred_resp;
  common::addr_t btb_tag_q[BR_PRED_BTB_SIZE];
  common::addr_t btb_target_q[BR_PRED_BTB_SIZE];
  logic btb_valid_q[BR_PRED_BTB_SIZE];
  btb_idx_t pred_idx;
  btb_idx_t update_idx;
  logic btb_hit;
  common::addr_t seq_pc;
  common::addr_t pred_target;
  logic [63:0] correct_cnt_q;
  logic [63:0] incorrect_cnt_q;
  logic train_fire;

  assign pred_req = core_frontend_pkg::br_pred_req_t'(pred_i.req_data);
  assign pred_idx = btb_idx_t'(pred_req.pc[BR_PRED_BTB_LOG_SIZE+1 : 2]);
  assign update_idx = btb_idx_t'(pred_req.ctrl_data.origin[BR_PRED_BTB_LOG_SIZE+1 : 2]);
  assign btb_hit = btb_valid_q[pred_idx] && btb_tag_q[pred_idx] == pred_req.pc;
  assign seq_pc = pred_req.pc + 4;
  assign pred_target = btb_hit ? btb_target_q[pred_idx] : seq_pc;
  assign train_fire = pred_i.valid && pred_req.ctrl;

  assign pred_i.accept = pred_i.valid;
  assign pred_i.done = pred_i.valid;
  assign pred_i.resp_data = pred_resp;

  always_comb begin : pred_driver
    pred_resp.pc_packet = '{
        pc: pred_req.pc,
        pred_info: '{
            target: pred_target
        }
    };
    pred_resp.next_pc = pred_target;

    if (pred_req.ctrl && !pred_req.ctrl_data.pred_correct) begin
      pred_resp.pc_packet.pc = pred_req.ctrl_data.target;
      pred_resp.pc_packet.pred_info.target = pred_req.ctrl_data.target + 4;
      pred_resp.next_pc = pred_req.ctrl_data.target;
    end
  end : pred_driver

  always_ff @(posedge clk_i) begin : btb_reg_driver
    if (rst_i) begin
      for (int i = 0; i < BR_PRED_BTB_SIZE; i++) begin
        btb_valid_q[i]  <= 1'b0;
        btb_tag_q[i]    <= '0;
        btb_target_q[i] <= '0;
      end
      correct_cnt_q   <= '0;
      incorrect_cnt_q <= '0;
    end else if (train_fire) begin
      btb_tag_q[update_idx] <= pred_req.ctrl_data.origin;
      if (pred_req.ctrl_data.take_branch) begin
        btb_valid_q[update_idx]  <= 1'b1;
        btb_target_q[update_idx] <= pred_req.ctrl_data.target;
      end else begin
        btb_valid_q[update_idx]  <= 1'b0;
        btb_target_q[update_idx] <= '0;
      end

      if (pred_req.ctrl_data.pred_correct) begin
        correct_cnt_q <= correct_cnt_q + 64'd1;
      end else begin
        incorrect_cnt_q <= incorrect_cnt_q + 64'd1;
      end
    end
  end : btb_reg_driver

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("branch_pred", $sformatf(
                           "rst=%0b valid=%0b pc=%016h idx=%0d hit=%0b ctrl=%0b ctrl_correct=%0b ctrl_take=%0b update_idx=%0d ctrl_origin=%016h ctrl_target=%016h pred_pc=%016h pred_target=%016h next_pc=%016h correct_cnt=%0d incorrect_cnt=%0d\n",
                           rst_i,
                           pred_i.valid,
                           pred_req.pc,
                           pred_idx,
                           btb_hit,
                           pred_req.ctrl,
                           pred_req.ctrl_data.pred_correct,
                           pred_req.ctrl_data.take_branch,
                           update_idx,
                           pred_req.ctrl_data.origin,
                           pred_req.ctrl_data.target,
                           pred_resp.pc_packet.pc,
                           pred_resp.pc_packet.pred_info.target,
                           pred_resp.next_pc,
                           correct_cnt_q,
                           incorrect_cnt_q
                           ));
    core_log_pkg::perf_log("branch_pred", $sformatf(
                           "correct=%0d incorrect=%0d train=%0b pred_valid=%0b btb_hit=%0b pc=%016h target=%016h\n",
                           correct_cnt_q,
                           incorrect_cnt_q,
                           train_fire,
                           pred_i.valid,
                           btb_hit,
                           pred_req.pc,
                           pred_target
                           ));
  end

endmodule

`endif
