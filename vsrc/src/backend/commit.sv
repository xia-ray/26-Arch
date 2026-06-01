`ifndef BACKEND_COMMIT_SV
`define BACKEND_COMMIT_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module commit
(
  input logic clk, rst,
  // rob head
  input logic rob_head_valid,
  input core_backend_pkg::reorder_buffer_entry_t rob_head,
  output logic rob_head_ack,
  // core register file
  output core_backend_pkg::creg_wreq_t creg_wreq
);

assign rob_head_ack = rob_head_valid & rob_head.complete;

always_ff @(posedge clk) begin : commit_driver
  if (rst) begin
    creg_wreq <= '0;
  end else begin
    if (rob_head_valid & rob_head.complete) begin
      creg_wreq <= '{
        en: rob_head.creg_dst.wen,
        rd: rob_head.creg_dst.rd,
        data: rob_head.dst_data
      };
    end else
      creg_wreq <= '0;
  end
end

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("commit", $sformatf(
    "rst=%0b rob_valid=%0b rob_complete=%0b rob_ack=%0b pc=%016h instr=%08h creg_wen=%0b creg_rd=%0d dst_data=%016h creg_wreq.en=%0b creg_wreq.rd=%0d creg_wreq.data=%016h\n",
    rst, rob_head_valid, rob_head.complete, rob_head_ack, rob_head.pc,
    rob_head.instr_word, rob_head.creg_dst.wen, rob_head.creg_dst.rd,
    rob_head.dst_data, creg_wreq.en, creg_wreq.rd, creg_wreq.data));
end

endmodule;

`endif
