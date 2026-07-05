`ifndef FRONTEND_BRANCH_PRED_SV
`define FRONTEND_BRANCH_PRED_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/frontend/interface.sv"
`include "src/interface.sv"
`endif

module branch_pred
  import common::addr_t;
  import core_conf_pkg::BR_PRED_BTB_LOG_SIZE;
  import core_conf_pkg::BR_PRED_BTB_SIZE;
  import core_conf_pkg::BR_PRED_RAS_LOG_SIZE;
  import core_conf_pkg::BR_PRED_RAS_SIZE;
  import core_common_pkg::br_packet_t;
(
    input logic     clk, rst,
    br_pred.resp    resp_io,
    br_pred_update.receive  update_i
);

  typedef common::u2 bp_t;
  typedef logic[BR_PRED_BTB_LOG_SIZE - 1 : 0] btb_idx_t;
  typedef logic[BR_PRED_RAS_LOG_SIZE - 1 : 0] ras_idx_t;
  typedef logic[BR_PRED_RAS_LOG_SIZE : 0] ras_cnt_t;
  localparam bp_t STRONG_NTAKE = 2'b00;
  localparam bp_t WEAK_NTAKE = 2'b01;
  localparam bp_t WEAK_TAKE = 2'b10;
  localparam bp_t STRONG_TAKE = 2'b11;
  localparam bp_t DEFAULT_BP = WEAK_NTAKE; // weakly not 
  typedef struct packed {
    logic valid;
    logic[XLEN - BR_PRED_BTB_LOG_SIZE - 3 : 0] tag;
    addr_t origin, target;
    logic is_call, is_ret;
    bp_t bp;
  } btb_entry_t;
  btb_entry_t btb_entries[BR_PRED_BTB_SIZE];
  addr_t ras_entries[BR_PRED_RAS_SIZE];
  ras_cnt_t ras_cnt_q;

`ifndef SYNTHESIS
  longint unsigned perf_query_cycle_cnt;
  longint unsigned perf_tail_branch_cnt;
  longint unsigned perf_tail_taken_cnt;
  longint unsigned perf_update_cnt;
  longint unsigned perf_replace_cnt;
  longint unsigned perf_ras_push_cnt;
  longint unsigned perf_ras_pop_cnt;
  longint unsigned perf_ras_predict_cnt;
`endif

  /* Prediction Response */
  always_comb begin
    addr_t scan_pc;
    btb_entry_t hit_entry;

    scan_pc = resp_io.st_pc;
    hit_entry = '0;
    resp_io.tail_idx = '1;
    resp_io.tail_pc_br = 1'b0;
    resp_io.tail_pc_br_taken = 1'b0;
    resp_io.next_st = scan_pc + addr_t'(core_conf_pkg::ISSUE_WIDTH) * addr_t'(4);
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (btb_hit(scan_pc + 4 * i, btb_entries)) begin
        hit_entry = btb_entries[btb_idx(scan_pc + 4 * i)];
        resp_io.tail_idx = core_conf_pkg::ISSUE_LOG_WIDTH'(i);
        resp_io.tail_pc_br = 1'b1;
        resp_io.tail_pc_br_taken = hit_entry.bp >= WEAK_TAKE;
        if (resp_io.tail_pc_br_taken) begin
          resp_io.next_st = hit_entry.is_ret && !ras_empty(ras_cnt_q) ?
              ras_top(ras_entries, ras_cnt_q) :
              hit_entry.target;
        end else begin
          resp_io.next_st = scan_pc + (addr_t'(i) + addr_t'(1)) * addr_t'(4);
        end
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
      for (int i = 0; i < BR_PRED_RAS_SIZE; i++) begin
        ras_entries[i] <= '0;
      end
      ras_cnt_q <= '0;
    end else begin
      if (update_i.valid) begin
        btb_idx_t update_idx;
        btb_entry_t entry_d;
        ras_cnt_t ras_cnt_d;
        addr_t ras_d[BR_PRED_RAS_SIZE];

        update_idx = btb_idx(update_i.br_packet.origin);
        entry_d = btb_entries[update_idx];
        ras_cnt_d = ras_cnt_q;
        ras_d = ras_entries;
        if (btb_entry_hit(update_i.br_packet.origin, entry_d)) begin : update_entry
          if (entry_d.target != update_i.br_packet.target) begin : update_target
            entry_d = new_btb_entry(update_i.br_packet);
          end : update_target
          else begin : update_bp
            if (
                !(entry_d.bp == STRONG_NTAKE &&
                    !update_i.br_packet.take_branch) &&
                !(entry_d.bp == STRONG_TAKE &&
                    update_i.br_packet.take_branch)
            ) begin
              entry_d.bp = update_i.br_packet.take_branch ? entry_d.bp + 1 :
                                                            entry_d.bp - 1;
            end
          end : update_bp
        end : update_entry
        else begin : insert_entry
          entry_d = new_btb_entry(update_i.br_packet);
        end : insert_entry
        btb_entries[update_idx] <= entry_d;

        if (update_i.br_packet.take_branch && update_i.br_packet.is_call) begin
          ras_d[ras_next_idx(ras_cnt_d)] = update_i.br_packet.origin + addr_t'(4);
          if (!ras_full(ras_cnt_d)) begin
            ras_cnt_d++;
          end
        end
        if (update_i.br_packet.take_branch && update_i.br_packet.is_ret) begin
          if (!ras_empty(ras_cnt_d)) begin
            ras_cnt_d--;
          end
        end
        ras_entries <= ras_d;
        ras_cnt_q <= ras_cnt_d;
      end
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    btb_entry_t update_entry;

    update_entry = btb_entries[btb_idx(update_i.br_packet.origin)];
    if (rst) begin
      perf_query_cycle_cnt <= '0;
      perf_tail_branch_cnt <= '0;
      perf_tail_taken_cnt <= '0;
      perf_update_cnt <= '0;
      perf_replace_cnt <= '0;
      perf_ras_push_cnt <= '0;
      perf_ras_pop_cnt <= '0;
      perf_ras_predict_cnt <= '0;
    end else begin
      perf_query_cycle_cnt <= perf_query_cycle_cnt + 1;
      perf_tail_branch_cnt <= perf_tail_branch_cnt + longint'(resp_io.tail_pc_br);
      perf_tail_taken_cnt <= perf_tail_taken_cnt +
          longint'(resp_io.tail_pc_br && resp_io.tail_pc_br_taken);
      perf_update_cnt <= perf_update_cnt + longint'(update_i.valid);
      perf_replace_cnt <= perf_replace_cnt + longint'(update_i.valid &&
          update_entry.valid &&
          !btb_entry_hit(update_i.br_packet.origin, update_entry));
      perf_ras_push_cnt <= perf_ras_push_cnt +
          longint'(update_i.valid && update_i.br_packet.take_branch && update_i.br_packet.is_call);
      perf_ras_pop_cnt <= perf_ras_pop_cnt +
          longint'(update_i.valid && update_i.br_packet.take_branch && update_i.br_packet.is_ret);
      perf_ras_predict_cnt <= perf_ras_predict_cnt +
          longint'(resp_io.tail_pc_br && resp_io.tail_pc_br_taken &&
                   btb_entry_hit(resp_io.st_pc + addr_t'(resp_io.tail_idx) * addr_t'(4),
                                 btb_entries[btb_idx(
                                   resp_io.st_pc + addr_t'(resp_io.tail_idx) * addr_t'(4)
                                 )]) &&
                   btb_entries[btb_idx(
                     resp_io.st_pc + addr_t'(resp_io.tail_idx) * addr_t'(4)
                   )].is_ret &&
                   !ras_empty(ras_cnt_q));
    end
  end
`endif

  function automatic btb_entry_t new_btb_entry(input br_packet_t br_packet);
    return btb_entry_t'{
      valid: 1'b1,
      tag:    btb_tag(br_packet.origin),
      origin: br_packet.origin,
      target: br_packet.target,
      is_call: br_packet.is_call,
      is_ret:  br_packet.is_ret,
      bp:     br_packet.take_branch ? WEAK_TAKE : WEAK_NTAKE
    };
  endfunction

  function automatic logic ras_empty(input ras_cnt_t count);
    return count == '0;
  endfunction

  function automatic logic ras_full(input ras_cnt_t count);
    return count == ras_cnt_t'(BR_PRED_RAS_SIZE);
  endfunction

  function automatic ras_idx_t ras_next_idx(input ras_cnt_t count);
    if (ras_full(count)) begin
      return ras_top_idx(count);
    end
    return ras_idx_t'(count[BR_PRED_RAS_LOG_SIZE - 1 : 0]);
  endfunction

  function automatic ras_idx_t ras_top_idx(input ras_cnt_t count);
    return ras_idx_t'(count[BR_PRED_RAS_LOG_SIZE - 1 : 0] - ras_idx_t'(1));
  endfunction

  function automatic addr_t ras_top(
    input addr_t entries[BR_PRED_RAS_SIZE],
    input ras_cnt_t count
  );
    return entries[ras_top_idx(count)];
  endfunction

  function automatic logic btb_hit(
    input addr_t origin,
    input btb_entry_t entries[BR_PRED_BTB_SIZE]
  );
    return btb_entry_hit(origin, entries[btb_idx(origin)]);
  endfunction

  function automatic logic btb_entry_hit(
    input addr_t origin,
    input btb_entry_t entry
  );
    return entry.valid && entry.tag == btb_tag(origin);
  endfunction

  function automatic btb_idx_t btb_idx(
    input addr_t pc
  );
    return pc[BR_PRED_BTB_LOG_SIZE + 1 : 2];
  endfunction

  function automatic logic[XLEN - BR_PRED_BTB_LOG_SIZE - 3 : 0] btb_tag(
    input addr_t pc
  );
    return pc[XLEN - 1 : BR_PRED_BTB_LOG_SIZE + 2];
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      if (update_i.valid) begin
        btb_idx_t update_idx;
        btb_entry_t entry_d;

        update_idx = btb_idx(update_i.br_packet.origin);
        entry_d = btb_entries[update_idx];
        if (btb_entry_hit(update_i.br_packet.origin, entry_d)) begin
          if (entry_d.target != update_i.br_packet.target) begin
            entry_d = new_btb_entry(update_i.br_packet);
          end else begin
            if (
                !(entry_d.bp == STRONG_NTAKE &&
                    !update_i.br_packet.take_branch) &&
                !(entry_d.bp == STRONG_TAKE &&
                    update_i.br_packet.take_branch)
            ) begin
              entry_d.bp = update_i.br_packet.take_branch ? entry_d.bp + 1 :
                                                            entry_d.bp - 1;
            end
          end
        end else begin
          entry_d = new_btb_entry(update_i.br_packet);
        end
        core_log_pkg::perf_log(
          $sformatf("%m"),
          $sformatf(
            "queries=%0d tail_branches=%0d tail_taken=%0d updates=%0d replacements=%0d ras_push=%0d ras_pop=%0d ras_predict=%0d update=1 predict_cnt=%0d tail_br=%0b tail_taken=%0b ras_depth=%0d\n",
`ifndef SYNTHESIS
            perf_query_cycle_cnt,
            perf_tail_branch_cnt,
            perf_tail_taken_cnt,
            perf_update_cnt,
            perf_replace_cnt,
            perf_ras_push_cnt,
            perf_ras_pop_cnt,
            perf_ras_predict_cnt,
`else
            0, 0, 0, 0, 0, 0, 0, 0,
`endif
            int'(resp_io.tail_idx) + 1,
            resp_io.tail_pc_br,
            resp_io.tail_pc_br_taken,
            ras_cnt_q
          )
        );
        core_log_pkg::file_log(
          "branch_pred",
          $sformatf(
            "update origin=%016h target=%016h taken=%0b correct=%0b call=%0b ret=%0b idx=%0d bp=%0d ras_depth=%0d ras_top=%016h\n",
            update_i.br_packet.origin,
            update_i.br_packet.target,
            update_i.br_packet.take_branch,
            update_i.br_packet.pred_correct,
            update_i.br_packet.is_call,
            update_i.br_packet.is_ret,
            update_idx,
            entry_d.bp,
            ras_cnt_q,
            ras_empty(ras_cnt_q) ? '0 : ras_top(ras_entries, ras_cnt_q)
          )
        );
      end else begin
        core_log_pkg::perf_log(
          $sformatf("%m"),
          $sformatf(
            "queries=%0d tail_branches=%0d tail_taken=%0d updates=%0d replacements=%0d ras_push=%0d ras_pop=%0d ras_predict=%0d update=0 predict_cnt=%0d tail_br=%0b tail_taken=%0b ras_depth=%0d\n",
`ifndef SYNTHESIS
            perf_query_cycle_cnt,
            perf_tail_branch_cnt,
            perf_tail_taken_cnt,
            perf_update_cnt,
            perf_replace_cnt,
            perf_ras_push_cnt,
            perf_ras_pop_cnt,
            perf_ras_predict_cnt,
`else
            0, 0, 0, 0, 0, 0, 0, 0,
`endif
            int'(resp_io.tail_idx) + 1,
            resp_io.tail_pc_br,
            resp_io.tail_pc_br_taken,
            ras_cnt_q
          )
        );
        core_log_pkg::file_log(
          "branch_pred",
          $sformatf(
            "predict st_pc=%016h next_st=%016h tail_idx=%0d tail_br=%0b tail_taken=%0b ras_depth=%0d ras_top=%016h\n",
            resp_io.st_pc,
            resp_io.next_st,
            resp_io.tail_idx,
            resp_io.tail_pc_br,
            resp_io.tail_pc_br_taken,
            ras_cnt_q,
            ras_empty(ras_cnt_q) ? '0 : ras_top(ras_entries, ras_cnt_q)
          )
        );
      end
    end
  end

endmodule

`endif
