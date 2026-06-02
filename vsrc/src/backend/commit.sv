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
  input logic clk, rst,
  // rob head
  input logic rob_head_valid,
  input core_backend_pkg::reorder_buffer_entry_t rob_head,
  output logic rob_head_ack,
  // lsq
  input logic lsq_head_valid,
  input core_backend_pkg::lsq_entry_t lsq_head,
  output logic lsq_head_ack,
  // core register file
  output core_backend_pkg::creg_wreq_t creg_wreq,
  // memory write bus
  output core_backend_pkg::mem_adapter_wreq_t mem_wreq,
  input core_backend_pkg::mem_adapter_wresp_t mem_wresp
);

logic in_store;
logic normal_commit_ready, ls_commit_ready, store_done;
core_backend_pkg::mem_adapter_wreq_t mem_wreq_reg;

assign normal_commit_ready = rob_head_valid && rob_head.complete &&
  !rob_head.is_ls;
assign ls_commit_ready = rob_head_valid && rob_head.complete &&
  rob_head.is_ls && lsq_head_valid && lsq_head.sync;
assign store_done = in_store && mem_wresp.done;
assign rob_head_ack = normal_commit_ready ||
  (ls_commit_ready && lsq_head.ls_type != LS_STORE) ||
  store_done;
assign lsq_head_ack = (ls_commit_ready && lsq_head.ls_type != LS_STORE) ||
  store_done;
assign mem_wreq = mem_wreq_reg;

always_ff @(posedge clk) begin : commit_driver
  if (rst) begin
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
    end else if (!in_store && ls_commit_ready) begin
      if (lsq_head.ls_type == LS_STORE) begin
        in_store <= 1'b1;
        mem_wreq_reg <= mem_wreq_from_lsq_head(lsq_head);
      end else begin
        creg_wreq <= creg_wreq_from_rob_head(rob_head);
      end
    end
  end
end

function automatic core_backend_pkg::creg_wreq_t creg_wreq_from_rob_head(
  input core_backend_pkg::reorder_buffer_entry_t rob_head
);
  return '{
    en: rob_head.creg_dst.wen,
    rd: rob_head.creg_dst.rd,
    data: rob_head.dst_data
  };
endfunction

function automatic core_backend_pkg::mem_adapter_wreq_t mem_wreq_from_lsq_head(
  input core_backend_pkg::lsq_entry_t lsq_head
);
  return '{
    valid: 1'b1,
    size: lsq_head.size,
    strobe: lsq_head.strobe,
    addr: lsq_head.addr,
    data: lsq_head.data
  };
endfunction

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("commit", $sformatf(
    "rst=%0b rob_valid=%0b rob_complete=%0b rob_ack=%0b is_ls=%0b lsq_valid=%0b lsq_sync=%0b lsq_type=%0d lsq_ack=%0b in_store=%0b mem_valid=%0b mem_done=%0b pc=%016h instr=%08h creg_wen=%0b creg_rd=%0d dst_data=%016h creg_wreq.en=%0b creg_wreq.rd=%0d creg_wreq.data=%016h\n",
    rst, rob_head_valid, rob_head.complete, rob_head_ack, rob_head.is_ls,
    lsq_head_valid, lsq_head.sync, lsq_head.ls_type, lsq_head_ack,
    in_store, mem_wreq.valid, mem_wresp.done, rob_head.pc,
    rob_head.instr_word, rob_head.creg_dst.wen, rob_head.creg_dst.rd,
    rob_head.dst_data, creg_wreq.en, creg_wreq.rd, creg_wreq.data));
end

endmodule

`endif
