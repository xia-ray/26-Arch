`ifndef BACKEND_ISSUE_QUEUE_WAKEUP_SV
`define BACKEND_ISSUE_QUEUE_WAKEUP_SV

`ifdef VERILATOR
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/interface.sv"
`endif

module issue_queue_wakeup
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
(
    input core_backend_pkg::issue_queue_entry_t entries_i[ISSUE_QUEUE_SIZE],
    prf_write.receive preg_wreq_i,
    input core_backend_pkg::bypass_status_t bypass_status_i,
    output logic rs1_wakeup_o[ISSUE_QUEUE_SIZE],
    output logic rs2_wakeup_o[ISSUE_QUEUE_SIZE]
);

  always_comb begin
    logic wb_valid[core_conf_pkg::ISSUE_WIDTH];
    core_backend_pkg::preg_addr_t wb_rd[core_conf_pkg::ISSUE_WIDTH];

    // default
    rs1_wakeup_o = '{default: 1'b0};
    rs2_wakeup_o = '{default: 1'b0};
    wb_valid = '{default: 1'b0};
    wb_rd = '{default: '0};

    // normal dataflow
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      wb_valid[i] = preg_wreq_i.valid[i];
      wb_rd[i] = preg_wreq_i.rd[i];
    end

    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      rs1_wakeup_o[i] =
          entries_i[i].valid &&
          !entries_i[i].rs1_ready &&
          (get_wakeup(entries_i[i].packet.reg_path.src.rs1, wb_valid, wb_rd) ||
           get_bypass_wakeup(entries_i[i].packet.reg_path.src.rs1));
      rs2_wakeup_o[i] =
          entries_i[i].valid &&
          !entries_i[i].rs2_ready &&
          entries_i[i].packet.reg_path.src.use_rs2 &&
          (get_wakeup(entries_i[i].packet.reg_path.src.rs2, wb_valid, wb_rd) ||
           get_bypass_wakeup(entries_i[i].packet.reg_path.src.rs2));
    end

    // control overwrite
  end

  function automatic logic get_wakeup(
    input core_backend_pkg::preg_addr_t rs,
    input logic wb_valid[core_conf_pkg::ISSUE_WIDTH],
    input core_backend_pkg::preg_addr_t wb_rd[core_conf_pkg::ISSUE_WIDTH]
  );
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (wb_valid[i] && wb_rd[i] != '0 && wb_rd[i] == rs) begin
        return 1'b1;
      end
    end
    return 1'b0;
  endfunction

  function automatic logic get_bypass_wakeup(input core_backend_pkg::preg_addr_t rs);
    return rs != '0 && bypass_status_i.valid[rs];
  endfunction

endmodule

`endif
