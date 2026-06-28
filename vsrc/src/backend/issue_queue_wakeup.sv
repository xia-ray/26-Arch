`ifndef BACKEND_ISSUE_QUEUE_WAKEUP_SV
`define BACKEND_ISSUE_QUEUE_WAKEUP_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/interface.sv"
`endif

module issue_queue_wakeup
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
(
    input core_backend_pkg::issue_queue_entry_t entries_i[ISSUE_QUEUE_SIZE],
    input core_backend_pkg::bypass_status_t bypass_status_i,
    output logic rs1_wakeup_o[ISSUE_QUEUE_SIZE],
    output logic rs2_wakeup_o[ISSUE_QUEUE_SIZE],
    output logic rs1_data_valid_o[ISSUE_QUEUE_SIZE],
    output common::word_t rs1_data_o[ISSUE_QUEUE_SIZE],
    output logic rs2_data_valid_o[ISSUE_QUEUE_SIZE],
    output common::word_t rs2_data_o[ISSUE_QUEUE_SIZE]
);

  always_comb begin
    // default
    rs1_wakeup_o = '{default: 1'b0};
    rs2_wakeup_o = '{default: 1'b0};
    rs1_data_valid_o = '{default: 1'b0};
    rs2_data_valid_o = '{default: 1'b0};
    rs1_data_o = '{default: '0};
    rs2_data_o = '{default: '0};

    // normal dataflow
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (entries_i[i].valid && !entries_i[i].rs1_ready) begin
        rs1_wakeup_o[i] =
            get_src_data(
              entries_i[i].packet.reg_path.src.rs1,
              rs1_data_o[i]
            );
        rs1_data_valid_o[i] = rs1_wakeup_o[i];
      end
      if (entries_i[i].valid && !entries_i[i].rs2_ready &&
          entries_i[i].packet.reg_path.src.use_rs2) begin
        rs2_wakeup_o[i] =
            get_src_data(
              entries_i[i].packet.reg_path.src.rs2,
              rs2_data_o[i]
            );
        rs2_data_valid_o[i] = rs2_wakeup_o[i];
      end
    end

    // control overwrite
  end

  function automatic logic get_src_data(
    input core_backend_pkg::preg_addr_t rs,
    output common::word_t data
  );
    data = '0;
    if (rs == '0) begin
      return 1'b1;
    end
    if (bypass_status_i.valid[rs]) begin
      data = bypass_status_i.data[rs];
      return 1'b1;
    end
    return 1'b0;
  endfunction

endmodule

`endif
