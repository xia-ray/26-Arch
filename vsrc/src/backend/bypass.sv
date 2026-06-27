`ifndef BACKEND_BYPASS_SV
`define BACKEND_BYPASS_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module bypass
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::bypass_emit_t;
(
    input logic clk, rst,
    input logic alu_bypass_valid_i[ALU_CNT - 1 : 0],
    input bypass_emit_t alu_bypass_i[ALU_CNT - 1 : 0],
    input logic mul_bypass_valid_i[MUL_CNT - 1 : 0],
    input bypass_emit_t mul_bypass_i[MUL_CNT - 1 : 0],
    input logic div_bypass_valid_i[DIV_CNT - 1 : 0],
    input bypass_emit_t div_bypass_i[DIV_CNT - 1 : 0],
    input logic bru_bypass_valid_i[BRU_CNT - 1 : 0],
    input bypass_emit_t bru_bypass_i[BRU_CNT - 1 : 0],
    input logic lsu_bypass_valid_i[LSU_CNT - 1 : 0],
    input bypass_emit_t lsu_bypass_i[LSU_CNT - 1 : 0],
    prf_write.receive preg_wreq_i,
    pipeline_ctrl.receive pipeline_ctrl_i,
    output core_backend_pkg::bypass_status_t status_o
);

  logic valid_d[core_conf_pkg::PREG_SIZE];
  logic valid_q[core_conf_pkg::PREG_SIZE];
  bypass_emit_t entry_d[core_conf_pkg::PREG_SIZE];
  bypass_emit_t entry_q[core_conf_pkg::PREG_SIZE];

`ifndef SYNTHESIS
  longint unsigned perf_insert_cnt;
  longint unsigned perf_clear_cnt;
  longint unsigned perf_flush_cnt;
  longint unsigned perf_occupancy_cycles;
`endif

  always_comb begin
    // default
    for (int i = 0; i < core_conf_pkg::PREG_SIZE; i++) begin
      status_o.valid[i] = valid_q[i];
      status_o.data[i] = entry_q[i].data;
    end

    // normal dataflow

    // control overwrite
  end

  always_comb begin
    // default
    valid_d = valid_q;
    entry_d = entry_q;

    // normal dataflow
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (preg_wreq_i.valid[i] && preg_wreq_i.rd[i] != '0) begin
        valid_d[preg_wreq_i.rd[i]] = 1'b0;
        entry_d[preg_wreq_i.rd[i]] = '0;
      end
    end

    for (int i = 0; i < ALU_CNT; i++) begin
      if (alu_bypass_valid_i[i]) begin
        valid_d[alu_bypass_i[i].rd] = 1'b1;
        entry_d[alu_bypass_i[i].rd] = alu_bypass_i[i];
      end
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      if (mul_bypass_valid_i[i]) begin
        valid_d[mul_bypass_i[i].rd] = 1'b1;
        entry_d[mul_bypass_i[i].rd] = mul_bypass_i[i];
      end
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      if (div_bypass_valid_i[i]) begin
        valid_d[div_bypass_i[i].rd] = 1'b1;
        entry_d[div_bypass_i[i].rd] = div_bypass_i[i];
      end
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      if (bru_bypass_valid_i[i]) begin
        valid_d[bru_bypass_i[i].rd] = 1'b1;
        entry_d[bru_bypass_i[i].rd] = bru_bypass_i[i];
      end
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      if (lsu_bypass_valid_i[i]) begin
        valid_d[lsu_bypass_i[i].rd] = 1'b1;
        entry_d[lsu_bypass_i[i].rd] = lsu_bypass_i[i];
      end
    end

    // control overwrite
    if (pipeline_ctrl_i.valid) begin
      for (int i = 0; i < core_conf_pkg::PREG_SIZE; i++) begin
        if (valid_d[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(pipeline_ctrl_i.ctrl, entry_d[i].spec_mask)) begin
            valid_d[i] = 1'b0;
            entry_d[i] = '0;
          end else begin
            entry_d[i].spec_mask =
                core_backend_pkg::ctrl_apply_mask(pipeline_ctrl_i.ctrl, entry_d[i].spec_mask);
          end
        end
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      valid_q <= '{default: 1'b0};
      entry_q <= '{default: '0};
    end else begin
      valid_q <= valid_d;
      entry_q <= entry_d;
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    int unsigned insert_cnt;
    int unsigned clear_cnt;
    int unsigned flush_cnt;
    int unsigned occupancy;

    insert_cnt = 0;
    clear_cnt = 0;
    flush_cnt = 0;
    occupancy = 0;
    for (int i = 0; i < core_conf_pkg::PREG_SIZE; i++) begin
      occupancy += int'(valid_q[i]);
      clear_cnt += int'(valid_q[i] && !valid_d[i] && !pipeline_ctrl_i.valid);
      flush_cnt += int'(
        pipeline_ctrl_i.valid &&
        valid_q[i] &&
        core_backend_pkg::ctrl_flush_packet(pipeline_ctrl_i.ctrl, entry_q[i].spec_mask)
      );
    end
    for (int i = 0; i < ALU_CNT; i++) begin
      insert_cnt += int'(alu_bypass_valid_i[i]);
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      insert_cnt += int'(mul_bypass_valid_i[i]);
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      insert_cnt += int'(div_bypass_valid_i[i]);
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      insert_cnt += int'(bru_bypass_valid_i[i]);
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      insert_cnt += int'(lsu_bypass_valid_i[i]);
    end

    if (rst) begin
      perf_insert_cnt <= '0;
      perf_clear_cnt <= '0;
      perf_flush_cnt <= '0;
      perf_occupancy_cycles <= '0;
    end else begin
      perf_insert_cnt <= perf_insert_cnt + longint'(insert_cnt);
      perf_clear_cnt <= perf_clear_cnt + longint'(clear_cnt);
      perf_flush_cnt <= perf_flush_cnt + longint'(flush_cnt);
      perf_occupancy_cycles <= perf_occupancy_cycles + longint'(occupancy);
    end
  end
`endif

  always_ff @(posedge clk) begin
    int unsigned occupancy;

    occupancy = 0;
    for (int i = 0; i < core_conf_pkg::PREG_SIZE; i++) begin
      occupancy += int'(valid_q[i]);
    end

    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "inserted=%0d cleared=%0d flushed=%0d occupancy=%0d curr_occupancy=%0d valid0=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_insert_cnt,
          perf_clear_cnt,
          perf_flush_cnt,
          perf_occupancy_cycles,
`else
          0, 0, 0, 0,
`endif
          occupancy,
          valid_q[0],
          pipeline_ctrl_i.valid
        )
      );
      core_log_pkg::file_log(
        "bypass",
        $sformatf(
          "occupancy=%0d insert_alu0=%0b insert_lsu0=%0b wb0=%0b ctrl=%0b\n",
          occupancy,
          alu_bypass_valid_i[0],
          lsu_bypass_valid_i[0],
          preg_wreq_i.valid[0],
          pipeline_ctrl_i.valid
        )
      );
    end
  end

endmodule

`endif
