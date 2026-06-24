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
  import core_common_pkg::br_packet_t;
(
    input logic     clk, rst,
    br_pred.resp    resp_io,
    br_pred_update.receive  update_i
);

  typedef common::u2 bp_t;
  typedef logic[BR_PRED_BTB_LOG_SIZE - 1 : 0] btb_idx_t;
  localparam bp_t STRONG_NTAKE = 2'b00;
  localparam bp_t WEAK_NTAKE = 2'b01;
  localparam bp_t WEAK_TAKE = 2'b10;
  localparam bp_t STRONG_TAKE = 2'b11;
  localparam bp_t DEFAULT_BP = WEAK_NTAKE; // weakly not 
  typedef struct packed {
    logic valid;
    logic[XLEN - BR_PRED_BTB_LOG_SIZE - 3 : 0] tag;
    addr_t origin, target;
    bp_t bp;
  } btb_entry_t;
  btb_entry_t btb_entries[BR_PRED_BTB_SIZE];

`ifndef SYNTHESIS
  longint unsigned perf_query_cycle_cnt;
  longint unsigned perf_tail_branch_cnt;
  longint unsigned perf_tail_taken_cnt;
  longint unsigned perf_update_cnt;
  longint unsigned perf_replace_cnt;
`endif

  /* Prediction Response */
  always_comb begin
    addr_t scan_pc;

    scan_pc = resp_io.st_pc;
    resp_io.tail_idx = '1;
    resp_io.tail_pc_br = 1'b0;
    resp_io.tail_pc_br_taken = 1'b0;
    resp_io.next_st = scan_pc + addr_t'(core_conf_pkg::ISSUE_WIDTH) * addr_t'(4);
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (btb_hit(scan_pc + 4 * i, btb_entries)) begin
        resp_io.tail_idx = core_conf_pkg::ISSUE_LOG_WIDTH'(i);
        resp_io.tail_pc_br = 1'b1;
        resp_io.tail_pc_br_taken = btb_entries[btb_idx(scan_pc + 4 * i)].bp >= WEAK_TAKE;
        resp_io.next_st = resp_io.tail_pc_br_taken ?
            btb_entries[btb_idx(scan_pc + 4 * i)].target :
            scan_pc + (addr_t'(i) + addr_t'(1)) * addr_t'(4);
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
        btb_idx_t update_idx;
        btb_entry_t entry_d;

        update_idx = btb_idx(update_i.br_packet.origin);
        entry_d = btb_entries[update_idx];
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
    end else begin
      perf_query_cycle_cnt <= perf_query_cycle_cnt + 1;
      perf_tail_branch_cnt <= perf_tail_branch_cnt + longint'(resp_io.tail_pc_br);
      perf_tail_taken_cnt <= perf_tail_taken_cnt +
          longint'(resp_io.tail_pc_br && resp_io.tail_pc_br_taken);
      perf_update_cnt <= perf_update_cnt + longint'(update_i.valid);
      perf_replace_cnt <= perf_replace_cnt + longint'(update_i.valid &&
          update_entry.valid &&
          !btb_entry_hit(update_i.br_packet.origin, update_entry));
    end
  end
`endif

  function automatic btb_entry_t new_btb_entry(input br_packet_t br_packet);
    return btb_entry_t'{
      valid: 1'b1,
      tag:    btb_tag(br_packet.origin),
      origin: br_packet.origin,
      target: br_packet.target,
      bp:     br_packet.take_branch ? WEAK_TAKE : WEAK_NTAKE
    };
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
        core_log_pkg::file_log(
          "branch_pred",
          $sformatf(
            "update origin=%016h target=%016h taken=%0b correct=%0b idx=%0d bp=%0d\n",
            update_i.br_packet.origin,
            update_i.br_packet.target,
            update_i.br_packet.take_branch,
            update_i.br_packet.pred_correct,
            update_idx,
            entry_d.bp
          )
        );
        core_log_pkg::perf_log(
          $sformatf("%m"),
          $sformatf(
            "queries=%0d tail_branches=%0d tail_taken=%0d updates=%0d replacements=%0d update=1 predict_cnt=%0d tail_br=%0b tail_taken=%0b\n",
`ifndef SYNTHESIS
            perf_query_cycle_cnt,
            perf_tail_branch_cnt,
            perf_tail_taken_cnt,
            perf_update_cnt,
            perf_replace_cnt,
`else
            0, 0, 0, 0, 0,
`endif
            int'(resp_io.tail_idx) + 1,
            resp_io.tail_pc_br,
            resp_io.tail_pc_br_taken
          )
        );
      end else begin
        core_log_pkg::file_log(
          "branch_pred",
          $sformatf(
            "predict st_pc=%016h next_st=%016h tail_idx=%0d tail_br=%0b tail_taken=%0b\n",
            resp_io.st_pc,
            resp_io.next_st,
            resp_io.tail_idx,
            resp_io.tail_pc_br,
            resp_io.tail_pc_br_taken
          )
        );
        core_log_pkg::perf_log(
          $sformatf("%m"),
          $sformatf(
            "queries=%0d tail_branches=%0d tail_taken=%0d updates=%0d replacements=%0d update=0 predict_cnt=%0d tail_br=%0b tail_taken=%0b\n",
`ifndef SYNTHESIS
            perf_query_cycle_cnt,
            perf_tail_branch_cnt,
            perf_tail_taken_cnt,
            perf_update_cnt,
            perf_replace_cnt,
`else
            0, 0, 0, 0, 0,
`endif
            int'(resp_io.tail_idx) + 1,
            resp_io.tail_pc_br,
            resp_io.tail_pc_br_taken
          )
        );
      end
    end
  end

endmodule

`endif
