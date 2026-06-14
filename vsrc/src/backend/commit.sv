`ifndef BACKEND_COMMIT_SV
`define BACKEND_COMMIT_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"
`include "src/uni_com.sv"

module commit
  import core_common_pkg::LS_STORE;
  import core_backend_pkg::rob_head_req_t;
  import core_backend_pkg::rob_head_resp_t;
  import core_backend_pkg::lsq_head_req_t;
(
    input logic clk_i,
    input logic rst_i,
    bi_com.req rob_head_o,
    bi_com.req lsq_head_o,
    uni_com.src lsq_free_o,
    uni_com.src creg_wreq_o,
    uni_com.src preg_free_o,
    uni_com.src rat_free_o,
    uni_com.src rat_snapshot_free_o,
    bi_com.req mem_write_o
);

  logic in_store;
  logic normal_commit_ready, load_commit_ready, store_commit_ready, store_done;
  core_backend_pkg::mem_adapter_wreq_t mem_wreq_reg;
  core_backend_pkg::creg_wreq_t creg_wreq;
  core_backend_pkg::preg_freq_t preg_freq;
  rob_head_req_t rob_head_req;
  rob_head_resp_t rob_head_resp;
  core_backend_pkg::reorder_buffer_entry_t rob_head;
  lsq_head_req_t lsq_head_req;
  core_backend_pkg::lsq_entry_t lsq_head;
  core_backend_pkg::mem_adapter_wreq_t mem_wreq;
  logic rob_head_ack;
  logic lsq_head_ack;

  assign rob_head_resp = rob_head_resp_t'(rob_head_o.resp_data);
  assign rob_head = rob_head_resp.entry;
  assign lsq_head = core_backend_pkg::lsq_entry_t'(lsq_head_o.resp_data);
  assign normal_commit_ready = rob_head_o.done && rob_head.complete && !rob_head.is_ls;
  assign load_commit_ready = rob_head_o.done && rob_head.complete &&
  rob_head.is_ls && lsq_head_o.done && lsq_head.sync && lsq_head.ls_type != LS_STORE;
  assign store_commit_ready = rob_head_o.done &&
  rob_head.is_ls && lsq_head_o.done && lsq_head.sync && lsq_head.ls_type == LS_STORE;
  assign store_done = in_store && mem_write_o.done;
  assign rob_head_ack = normal_commit_ready ||
  load_commit_ready ||
  store_done;
  assign lsq_head_ack = load_commit_ready || store_done;
  assign rob_head_req = '{consume: rob_head_ack};
  assign rob_head_o.valid = 1'b1;
  assign rob_head_o.req_data = rob_head_req;
  assign lsq_head_req = '{rob_idx: rob_head_resp.idx};
  assign lsq_head_o.valid = rob_head_o.done && rob_head.complete && rob_head.is_ls;
  assign lsq_head_o.req_data = lsq_head_req;
  assign lsq_free_o.valid = lsq_head_ack;
  assign lsq_free_o.data = rob_head_resp.idx;
  assign mem_write_o.valid = in_store;
  assign mem_write_o.req_data = mem_wreq_reg;
  assign mem_wreq = core_backend_pkg::mem_adapter_wreq_t'(mem_write_o.req_data);
  assign creg_wreq_o.valid = creg_wreq.en;
  assign creg_wreq_o.data = creg_wreq;
  assign preg_freq = '{
          en: rob_head_ack && rob_head.stale_preg_dst.wen,
          addr: rob_head.stale_preg_dst.rd
      };
  assign preg_free_o.valid = preg_freq.en;
  assign preg_free_o.data = preg_freq;
  assign rat_free_o.valid = rob_head_ack && rob_head.stale_preg_dst.wen;
  assign rat_free_o.data = rob_head.stale_preg_dst;
  assign rat_snapshot_free_o.valid = rob_head_ack && rob_head.stale_preg_dst.wen;
  assign rat_snapshot_free_o.data = rob_head.stale_preg_dst;

  always_ff @(posedge clk_i) begin : commit_driver
    if (rst_i) begin
      in_store <= 1'b0;
      creg_wreq <= '0;
      mem_wreq_reg <= '0;
    end else begin
      creg_wreq <= '0;

      if (store_done) begin
        in_store <= 1'b0;
        mem_wreq_reg <= '0;
        creg_wreq <= creg_wreq_from_rob_head(rob_head);
      end else if (!in_store && normal_commit_ready) begin
        creg_wreq <= creg_wreq_from_rob_head(rob_head);
      end else if (!in_store && load_commit_ready) begin
        creg_wreq <= creg_wreq_from_rob_head(rob_head);
      end else if (!in_store && store_commit_ready) begin
        in_store <= 1'b1;
        mem_wreq_reg <= mem_wreq_from_lsq_head(lsq_head);
      end
    end
  end

  function automatic core_backend_pkg::creg_wreq_t creg_wreq_from_rob_head(
      input core_backend_pkg::reorder_buffer_entry_t rob_head_i);
    return '{en: rob_head_i.creg_dst.wen, rd: rob_head_i.creg_dst.rd, data: rob_head_i.dst_data};
  endfunction

  function automatic core_backend_pkg::mem_adapter_wreq_t mem_wreq_from_lsq_head(
      input core_backend_pkg::lsq_entry_t lsq_head_i);
    return
    '{
        size: lsq_head_i.size,
        strobe: lsq_head_i.strobe,
        addr: lsq_head_i.addr,
        data: lsq_head_i.data
    }
    ;
  endfunction

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("commit", $sformatf(
                           "rst_i=%0b rob_valid=%0b rob_complete=%0b rob_ack=%0b is_ls=%0b load_ready=%0b store_ready=%0b lsq_valid=%0b lsq_sync=%0b lsq_type=%0d lsq_ack=%0b in_store=%0b mem_valid=%0b mem_done=%0b pc=%016h instr=%08h creg_wen=%0b creg_rd=%0d dst_data=%016h creg_wreq_o.en=%0b creg_wreq_o.rd=%0d creg_wreq_o.data=%016h\n",
                           rst_i,
                           rob_head_o.done,
                           rob_head.complete,
                           rob_head_ack,
                           rob_head.is_ls,
                           load_commit_ready,
                           store_commit_ready,
                           lsq_head_o.done,
                           lsq_head.sync,
                           lsq_head.ls_type,
                           lsq_head_ack,
                           in_store,
                           mem_write_o.valid,
                           mem_write_o.done,
                           rob_head.pc,
                           rob_head.instr_word,
                           rob_head.creg_dst.wen,
                           rob_head.creg_dst.rd,
                           rob_head.dst_data,
                           creg_wreq.en,
                           creg_wreq.rd,
                           creg_wreq.data
                           ));
  end

endmodule

`endif
