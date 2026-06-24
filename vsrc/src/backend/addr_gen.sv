`ifndef BACKEND_ADDR_GEN_SV
`define BACKEND_ADDR_GEN_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module addr_gen
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::LSQ_SIZE;
  import core_backend_pkg::issue_queue_entry_t;
(
    input logic clk, rst,
    input core_backend_pkg::issue_queue_entry_t entries_i[ISSUE_QUEUE_SIZE],
    input core_backend_pkg::lsq_issue_status_t lsq_status_i[LSQ_SIZE],
    input core_backend_pkg::rob_ptr_t rob_head_idx_i,
    prf_addr_read.req prf_rreq,
    lsq_addr_update.emit lsq_addr_update_o
);

  always_comb begin
    issue_queue_entry_t candidate;
    core_backend_pkg::rob_size_t candidate_order;
    logic candidate_valid;

    // default
    prf_rreq.rs1 = '0;
    prf_rreq.rs2 = '0;
    candidate_order = '1;
    candidate_valid = 1'b0;
    candidate = '0;

    // normal dataflow
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      core_backend_pkg::rob_size_t order;

      order = core_backend_pkg::rob_size_t'(
        entries_i[i].packet.rob_idx - rob_head_idx_i[core_conf_pkg::ROB_LOG_SIZE - 1 : 0]
      );
      if (is_addr_candidate(entries_i[i], lsq_status_i[entries_i[i].packet.lsq_idx]) &&
          (!candidate_valid || order < candidate_order)) begin
        candidate = entries_i[i];
        candidate_order = order;
        candidate_valid = 1'b1;
      end
    end

    prf_rreq.rs1 = candidate.packet.reg_path.src.rs1;
    prf_rreq.rs2 = candidate.packet.reg_path.src.rs2;

    // control overwrite
  end

  always_comb begin
    issue_queue_entry_t candidate;
    core_backend_pkg::rob_size_t candidate_order;
    logic candidate_valid;

    // default
    lsq_addr_update_o.valid = 1'b0;
    lsq_addr_update_o.data_valid = 1'b0;
    lsq_addr_update_o.entry_idx = '0;
    lsq_addr_update_o.addr = '0;
    lsq_addr_update_o.data = '0;
    candidate_order = '1;
    candidate_valid = 1'b0;
    candidate = '0;

    // normal dataflow
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      core_backend_pkg::rob_size_t order;

      order = core_backend_pkg::rob_size_t'(
        entries_i[i].packet.rob_idx - rob_head_idx_i[core_conf_pkg::ROB_LOG_SIZE - 1 : 0]
      );
      if (is_addr_candidate(entries_i[i], lsq_status_i[entries_i[i].packet.lsq_idx]) &&
          (!candidate_valid || order < candidate_order)) begin
        candidate = entries_i[i];
        candidate_order = order;
        candidate_valid = 1'b1;
      end
    end

    lsq_addr_update_o.valid = candidate_valid;
    lsq_addr_update_o.data_valid =
        candidate_valid && candidate.packet.instr.instr.ls_instr.ls_type == core_common_pkg::LS_STORE;
    lsq_addr_update_o.entry_idx = candidate.packet.lsq_idx;
    lsq_addr_update_o.addr = prf_rreq.data1 + candidate.packet.reg_path.src.imm;
    lsq_addr_update_o.data = prf_rreq.data2;

    // control overwrite
  end

  function automatic logic is_addr_candidate(
    input issue_queue_entry_t entry,
    input core_backend_pkg::lsq_issue_status_t status
  );
    return entry.valid &&
        entry.packet.instr.instr_type == core_common_pkg::INSTR_LS &&
        entry.packet.rs1_ready &&
        (entry.packet.instr.instr.ls_instr.ls_type != core_common_pkg::LS_STORE ||
         entry.packet.rs2_ready) &&
        !status.addr_ready;
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::file_log(
        "addr_gen",
        $sformatf(
          "valid=%0b entry=%0d addr=%016h data_valid=%0b rs1=%0d rs2=%0d data1=%016h data2=%016h\n",
          lsq_addr_update_o.valid,
          lsq_addr_update_o.entry_idx,
          lsq_addr_update_o.addr,
          lsq_addr_update_o.data_valid,
          prf_rreq.rs1,
          prf_rreq.rs2,
          prf_rreq.data1,
          prf_rreq.data2
        )
      );
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "valid=%0b data_valid=%0b entry=%0d\n",
          lsq_addr_update_o.valid,
          lsq_addr_update_o.data_valid,
          lsq_addr_update_o.entry_idx
        )
      );
    end
  end

endmodule

`endif
