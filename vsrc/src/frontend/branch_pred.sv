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

  /* Prediction Response */
  always_comb begin
    addr_t scan_pc;

    scan_pc = resp_io.use_rd ? resp_io.rd_pc : pred_target(resp_io.curr_pc, btb_entries);
    resp_io.next_pc = scan_pc;
    resp_io.tail_idx = '1;
    resp_io.tail_pc_br = 1'b0;
    resp_io.tail_pc_br_target = '0;
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (btb_hit(scan_pc + 4 * i, btb_entries) &&
          btb_entries[btb_idx(scan_pc + 4 * i)].bp >= WEAK_TAKE) begin
        resp_io.tail_idx = core_conf_pkg::ISSUE_LOG_WIDTH'(i);
        resp_io.tail_pc_br = 1'b1;
        resp_io.tail_pc_br_target = btb_entries[btb_idx(scan_pc + 4 * i)].target;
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
            "update=1 predict_cnt=%0d tail_br=%0b use_rd=%0b\n",
            int'(resp_io.tail_idx) + 1,
            resp_io.tail_pc_br,
            resp_io.use_rd
          )
        );
      end else begin
        core_log_pkg::file_log(
          "branch_pred",
          $sformatf(
            "predict curr_pc=%016h use_rd=%0b rd_pc=%016h next_pc=%016h tail_idx=%0d tail_br=%0b tail_target=%016h\n",
            resp_io.curr_pc,
            resp_io.use_rd,
            resp_io.rd_pc,
            resp_io.next_pc,
            resp_io.tail_idx,
            resp_io.tail_pc_br,
            resp_io.tail_pc_br_target
          )
        );
        core_log_pkg::perf_log(
          $sformatf("%m"),
          $sformatf(
            "update=0 predict_cnt=%0d tail_br=%0b use_rd=%0b\n",
            int'(resp_io.tail_idx) + 1,
            resp_io.tail_pc_br,
            resp_io.use_rd
          )
        );
      end
    end
  end

endmodule

`endif
