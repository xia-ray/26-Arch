`ifndef BACKEND_COMMIT_SV
`define BACKEND_COMMIT_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module commit
  import core_common_pkg::LS_STORE;
(
    input logic clk_i,
    input logic rst_i,
    // rob head
    input logic rob_head_valid_i,
    input core_backend_pkg::reorder_buffer_entry_t rob_head_i,
    output logic rob_head_ack_o,
    // lsq
    input logic lsq_head_valid_i,
    input core_backend_pkg::lsq_entry_t lsq_head_i,
    output logic lsq_head_ack_o,
    // core register file
    output core_backend_pkg::creg_wreq_t creg_wreq_o,
    // memory write bus
    output core_backend_pkg::mem_adapter_wreq_t mem_wreq_o,
    input core_backend_pkg::mem_adapter_wresp_t mem_wresp_i
);

  logic in_store;
  logic normal_commit_ready, ls_commit_ready, store_done;
  core_backend_pkg::mem_adapter_wreq_t mem_wreq_reg;

  assign normal_commit_ready = rob_head_valid_i && rob_head_i.complete && !rob_head_i.is_ls;
  assign ls_commit_ready = rob_head_valid_i && rob_head_i.complete &&
  rob_head_i.is_ls && lsq_head_valid_i && lsq_head_i.sync;
  assign store_done = in_store && mem_wresp_i.done;
  assign rob_head_ack_o = normal_commit_ready ||
  (ls_commit_ready && lsq_head_i.ls_type != LS_STORE) ||
  store_done;
  assign lsq_head_ack_o = (ls_commit_ready && lsq_head_i.ls_type != LS_STORE) || store_done;
  assign mem_wreq_o = mem_wreq_reg;

  always_ff @(posedge clk_i) begin : commit_driver
    if (rst_i) begin
      in_store <= 1'b0;
      creg_wreq_o <= '0;
      mem_wreq_reg <= '0;
    end else begin
      creg_wreq_o <= '0;

      if (store_done) begin
        in_store <= 1'b0;
        mem_wreq_reg <= '0;
        creg_wreq_o <= creg_wreq_from_rob_head(rob_head_i);
      end else if (!in_store && normal_commit_ready) begin
        creg_wreq_o <= creg_wreq_from_rob_head(rob_head_i);
      end else if (!in_store && ls_commit_ready) begin
        if (lsq_head_i.ls_type == LS_STORE) begin
          in_store <= 1'b1;
          mem_wreq_reg <= mem_wreq_from_lsq_head(lsq_head_i);
        end else begin
          creg_wreq_o <= creg_wreq_from_rob_head(rob_head_i);
        end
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
        valid: 1'b1,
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
                           "rst_i=%0b rob_valid=%0b rob_complete=%0b rob_ack=%0b is_ls=%0b lsq_valid=%0b lsq_sync=%0b lsq_type=%0d lsq_ack=%0b in_store=%0b mem_valid=%0b mem_done=%0b pc=%016h instr=%08h creg_wen=%0b creg_rd=%0d dst_data=%016h creg_wreq_o.en=%0b creg_wreq_o.rd=%0d creg_wreq_o.data=%016h\n",
                           rst_i,
                           rob_head_valid_i,
                           rob_head_i.complete,
                           rob_head_ack_o,
                           rob_head_i.is_ls,
                           lsq_head_valid_i,
                           lsq_head_i.sync,
                           lsq_head_i.ls_type,
                           lsq_head_ack_o,
                           in_store,
                           mem_wreq_o.valid,
                           mem_wresp_i.done,
                           rob_head_i.pc,
                           rob_head_i.instr_word,
                           rob_head_i.creg_dst.wen,
                           rob_head_i.creg_dst.rd,
                           rob_head_i.dst_data,
                           creg_wreq_o.en,
                           creg_wreq_o.rd,
                           creg_wreq_o.data
                           ));
  end

endmodule

`endif
