`ifndef FRONTEND_BRANCH_PRED_SV
`define FRONTEND_BRANCH_PRED_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/frontend/interface.sv"
`include "src/interface.sv"

module branch_pred
  import common::addr_t;
  import core_conf_pkg::BR_PRED_BTB_LOG_SIZE;
  import core_conf_pkg::BR_PRED_BTB_SIZE;
  import core_common_pkg::br_packet_t;
(
    input logic     clk, rst,
    br_pred.resp    resp_io,
    br_pred_update.receive  update_i
);

  typedef common::u2 bp_t;
  localparam bp_t STRONG_NTAKE = 2'b00;
  localparam bp_t WEAK_NTAKE = 2'b01;
  localparam bp_t WEAK_TAKE = 2'b10;
  localparam bp_t STRONG_TAKE = 2'b11;
  localparam bp_t DEFAULT_BP = WEAK_NTAKE; // weakly not 
  typedef struct packed {
    logic valid;
    logic[XLEN - BR_PRED_BTB_LOG_SIZE - 1 : 0] tag;
    addr_t origin, target;
    bp_t bp;
  } btb_entry_t;
  btb_entry_t btb_entries[BR_PRED_BTB_SIZE];

  /* Prediction Response */
  always_comb begin
    resp_io.next_pc = pred_target(resp_io.curr_pc, btb_entries);
    resp_io.tail_idx = ~1; // all valid
    for (int i = 1; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (btb_hit(resp_io.next_pc + 4 * i, btb_entries)) begin
        resp_io.tail_idx = core_conf_pkg::ISSUE_LOG_WIDTH'(i - 1);
        break;
      end
    end
  end

  /* Update */
  always_ff @(posedge clk) begin
    if (rst) begin
      for (int i = 0; i < BR_PRED_BTB_SIZE; i++) begin
        btb_entries[i].valid <= 1'b0;
      end
    end else begin
      if (update_i.valid) begin
        btb_entry_t entry_q = btb_entries[btb_idx(update_i.br_packet.origin)];
        if (
          btb_hit(update_i.br_packet.origin, btb_entries)
        ) begin : update_entry
          if (entry_q.target != update_i.br_packet.target) begin : update_target
            entry_q <= new_btb_entry(update_i.br_packet);
          end : update_target
          else begin : update_bp
            if (
                !(entry_q.bp == STRONG_NTAKE &&
                    !update_i.br_packet.take_branch) &&
                !(entry_q.bp == STRONG_TAKE &&
                    update_i.br_packet.take_branch)
            ) begin
              entry_q.bp <= update_i.br_packet.take_branch ? entry_q.bp + 1 :
                                                             entry_q.bp - 1;
            end
          end : update_bp
        end : update_entry
        else begin : insert_entry
            entry_q <= new_btb_entry(update_i.br_packet);
        end : insert_entry
      end
    end
  end

  function automatic btb_entry_t new_btb_entry(input br_packet_t br_packet);
    return btb_entry_t'{
      valid: 1'b1,
      tag:    btb_tag(br_packet.origin),
      origin: br_packet.origin,
      target: br_packet.target,
      bp:     br_packet.take_branch ? WEAK_TAKE : WEAK_NTAKE
    };
  endfunction

  function automatic addr_t pred_target(
    input addr_t origin,
    input btb_entry_t entries[BR_PRED_BTB_SIZE]
  );
    return (
        btb_hit(origin, entries) &&
        entries[btb_idx(origin)].bp >= WEAK_TAKE
      ) ? entries[btb_idx(origin)].target : origin + 4;
  endfunction

  function automatic logic btb_hit(
    input addr_t origin,
    input btb_entry_t entries[BR_PRED_BTB_SIZE]
  );
    return entries[btb_idx(origin)].valid &&
        entries[btb_idx(origin)].tag == btb_tag(origin);
  endfunction

  function automatic logic[BR_PRED_BTB_LOG_SIZE - 1 : 0] btb_idx(
    input addr_t pc
  );
    return pc[BR_PRED_BTB_LOG_SIZE - 1 : 0];
  endfunction

  function automatic logic[XLEN - BR_PRED_BTB_LOG_SIZE - 1 : 0] btb_tag(
    input addr_t pc
  );
    return pc[XLEN - 1 : BR_PRED_BTB_LOG_SIZE];
  endfunction

  /* Log */
  /*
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
  */

endmodule

`endif
