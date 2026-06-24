`ifndef BACKEND_ISSUE_QUEUE_STORAGE_SV
`define BACKEND_ISSUE_QUEUE_STORAGE_SV

`ifdef VERILATOR
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module issue_queue_storage
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::LSQ_SIZE;
(
    input logic clk, rst,
    dispatch_iq_reg.dst dispatch_i,
    input core_backend_pkg::preg_status_t preg_status_i,
    output core_backend_pkg::issue_queue_entry_t entries_o[ISSUE_QUEUE_SIZE],
    input logic[ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs1_i,
    input logic[ISSUE_QUEUE_SIZE - 1 : 0] wakeup_rs2_i,
    input core_backend_pkg::lsq_issue_status_t lsq_status_i[LSQ_SIZE],
    input logic[ISSUE_QUEUE_SIZE - 1 : 0] select_i
);

  core_backend_pkg::issue_queue_entry_t entries_d[ISSUE_QUEUE_SIZE];
  core_backend_pkg::issue_queue_entry_t entries_q[ISSUE_QUEUE_SIZE];

`ifndef SYNTHESIS
  longint unsigned perf_occupancy_cycles;
`endif

  assign entries_o = entries_q;

  always_comb begin
    // default
    entries_d = entries_q;
    dispatch_i.consume_cnt = '0;
    dispatch_i.ctrl = 1'b0;
    dispatch_i.ctrl_data = '0;

    // normal dataflow
    dispatch_i.consume_cnt = get_insert_cnt(entries_q, dispatch_i.valid_cnt);

    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (entries_d[i].valid) begin
        entries_d[i].packet.rs1_ready |= wakeup_rs1_i[i];
        entries_d[i].packet.rs2_ready |= wakeup_rs2_i[i];
        if (entries_d[i].packet.instr.instr_type == core_common_pkg::INSTR_LS) begin
          entries_d[i].packet.ls_possible_hazard =
              !lsq_status_i[entries_d[i].packet.lsq_idx].addr_ready ||
              lsq_status_i[entries_d[i].packet.lsq_idx].possible_hazard;
        end
        if (select_i[i]) begin
          entries_d[i].valid = 1'b0;
        end
      end
    end

    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < dispatch_i.consume_cnt) begin
        for (int slot = 0; slot < ISSUE_QUEUE_SIZE; slot++) begin
          if (!entries_d[slot].valid) begin
            entries_d[slot] = '{
              valid: 1'b1,
              packet: set_ready(dispatch_i.issue_packet[i], preg_status_i)
            };
            break;
          end
        end
      end
    end

    // control overwrite
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      entries_q <= '{default: '0};
      `ifndef SYNTHESIS
      perf_occupancy_cycles <= '0;
      `endif
    end else begin
      entries_q <= entries_d;
      `ifndef SYNTHESIS
      perf_occupancy_cycles <= perf_occupancy_cycles + longint'(get_occupancy(entries_q));
      `endif
    end
  end

  function automatic core_backend_pkg::issue_packet_t set_ready(
    input core_backend_pkg::issue_packet_t packet,
    input core_backend_pkg::preg_status_t status
  );
    core_backend_pkg::issue_packet_t out;

    out = packet;
    out.rs1_ready = status[packet.reg_path.src.rs1];
    out.rs2_ready = !packet.reg_path.src.use_rs2 || status[packet.reg_path.src.rs2];
    return out;
  endfunction

  function automatic core_common_pkg::issue_size_t get_insert_cnt(
    input core_backend_pkg::issue_queue_entry_t entries[ISSUE_QUEUE_SIZE],
    input core_common_pkg::issue_size_t requested_cnt
  );
    core_common_pkg::issue_size_t insert_cnt;

    insert_cnt = '0;
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (!entries[i].valid && insert_cnt < requested_cnt) begin
        insert_cnt++;
      end
    end
    return insert_cnt;
  endfunction

  function automatic int unsigned get_occupancy(
    input core_backend_pkg::issue_queue_entry_t entries[ISSUE_QUEUE_SIZE]
  );
    int unsigned occupancy;

    occupancy = 0;
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      occupancy += int'(entries[i].valid);
    end
    return occupancy;
  endfunction

  always_ff @(posedge clk) begin
    int unsigned occupancy;

    occupancy = get_occupancy(entries_q);

    if (!rst) begin
      core_log_pkg::file_log(
        "issue_queue_storage",
        $sformatf(
          "dispatch_cnt=%0d consume=%0d select=%b wakeup_rs1=%b wakeup_rs2=%b ctrl=%0b\n",
          dispatch_i.valid_cnt,
          dispatch_i.consume_cnt,
          select_i,
          wakeup_rs1_i,
          wakeup_rs2_i,
          dispatch_i.ctrl
        )
      );
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "occupancy=%0d curr_occupancy=%0d dispatch_cnt=%0d consume=%0d select_cnt=%0d ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_occupancy_cycles,
`else
          0,
`endif
          occupancy,
          dispatch_i.valid_cnt,
          dispatch_i.consume_cnt,
          $countones(select_i),
          dispatch_i.ctrl
        )
      );
    end
  end

endmodule

`endif
