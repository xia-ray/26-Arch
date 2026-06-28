`ifndef BACKEND_FN_UNIT_ADDR_GEN_SV
`define BACKEND_FN_UNIT_ADDR_GEN_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module addr_gen
  import core_backend_pkg::addr_gen_exec_packet_t;
  #(
    parameter int unsigned AddrGenIdx = 0
  )
(
    input logic clk, rst,
    iq_addr_gen_reg.dst exec_packet_i,
    pipeline_ctrl.receive pipeline_ctrl_i,
    lsq_addr_update.emit lsq_addr_update_o
);

  typedef struct packed {
    logic valid;
    logic data_valid;
    core_backend_pkg::lsq_idx_t entry_idx;
    common::addr_t addr;
    common::word_t data;
    core_backend_pkg::preg_dst_t dst_reg;
    core_common_pkg::ls_instr_t instr;
    core_backend_pkg::rob_idx_t rob_idx;
    core_backend_pkg::spec_mask_t instr_mask;
  } addr_gen_update_t;

  addr_gen_update_t update_d, update_q;

`ifndef SYNTHESIS
  longint unsigned perf_input_valid_cnt;
  longint unsigned perf_input_consume_cnt;
  longint unsigned perf_update_cnt;
  longint unsigned perf_store_data_cnt;
  longint unsigned perf_ctrl_drop_cnt;
`endif

  always_comb begin
    addr_gen_exec_packet_t packet;

    // default
    packet = exec_packet_i.exec_packet[AddrGenIdx];
    update_d = '0;
    exec_packet_i.consume[AddrGenIdx] = 1'b0;
    exec_packet_i.ctrl[AddrGenIdx] = pipeline_ctrl_i.valid;
    exec_packet_i.ctrl_data[AddrGenIdx] = pipeline_ctrl_i.ctrl;

    // normal dataflow
    if (exec_packet_i.valid[AddrGenIdx]) begin
      exec_packet_i.consume[AddrGenIdx] = 1'b1;
      update_d = make_update(packet);
    end

    // control overwrite
    if (pipeline_ctrl_i.valid && update_d.valid) begin
      if (core_backend_pkg::ctrl_flush_packet(pipeline_ctrl_i.ctrl, update_d.instr_mask)) begin
        update_d = '0;
      end else begin
        update_d.instr_mask =
            core_backend_pkg::ctrl_apply_mask(pipeline_ctrl_i.ctrl, update_d.instr_mask);
      end
    end
  end

  always_comb begin
    // default
    lsq_addr_update_o.valid = update_q.valid;
    lsq_addr_update_o.data_valid = update_q.data_valid;
    lsq_addr_update_o.entry_idx = update_q.entry_idx;
    lsq_addr_update_o.addr = update_q.addr;
    lsq_addr_update_o.data = update_q.data;
    lsq_addr_update_o.dst_reg = update_q.dst_reg;
    lsq_addr_update_o.instr = update_q.instr;
    lsq_addr_update_o.rob_idx = update_q.rob_idx;
    lsq_addr_update_o.instr_mask = update_q.instr_mask;

    // normal dataflow

    // control overwrite
    if (pipeline_ctrl_i.valid && update_q.valid &&
        core_backend_pkg::ctrl_flush_packet(pipeline_ctrl_i.ctrl, update_q.instr_mask)) begin
      lsq_addr_update_o.valid = 1'b0;
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      update_q <= '0;
    end else begin
      update_q <= update_d;
    end
  end

  function automatic addr_gen_update_t make_update(input addr_gen_exec_packet_t packet);
    common::addr_t addr;

    addr = packet.src_data.data1 + packet.src_data.imm;
    return '{
      valid: 1'b1,
      data_valid: packet.instr.ls_type == core_common_pkg::LS_STORE,
      entry_idx: packet.lsq_idx,
      addr: addr,
      data: packet.src_data.data2,
      dst_reg: packet.dst_reg,
      instr: packet.instr,
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_input_valid_cnt <= '0;
      perf_input_consume_cnt <= '0;
      perf_update_cnt <= '0;
      perf_store_data_cnt <= '0;
      perf_ctrl_drop_cnt <= '0;
    end else begin
      perf_input_valid_cnt <=
          perf_input_valid_cnt + longint'(exec_packet_i.valid[AddrGenIdx]);
      perf_input_consume_cnt <=
          perf_input_consume_cnt + longint'(exec_packet_i.consume[AddrGenIdx]);
      perf_update_cnt <= perf_update_cnt + longint'(lsq_addr_update_o.valid);
      perf_store_data_cnt <=
          perf_store_data_cnt + longint'(lsq_addr_update_o.valid && lsq_addr_update_o.data_valid);
      perf_ctrl_drop_cnt <= perf_ctrl_drop_cnt +
          longint'(pipeline_ctrl_i.valid && update_q.valid && !lsq_addr_update_o.valid);
    end
  end
`endif

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "input_valid=%0d input_consume=%0d updates=%0d store_data=%0d ctrl_drops=%0d in_valid=%0b in_consume=%0b update_q=%0b update=%0b data_valid=%0b\n",
`ifndef SYNTHESIS
          perf_input_valid_cnt,
          perf_input_consume_cnt,
          perf_update_cnt,
          perf_store_data_cnt,
          perf_ctrl_drop_cnt,
`else
          0, 0, 0, 0, 0,
`endif
          exec_packet_i.valid[AddrGenIdx],
          exec_packet_i.consume[AddrGenIdx],
          update_q.valid,
          lsq_addr_update_o.valid,
          lsq_addr_update_o.data_valid
        )
      );
      core_log_pkg::file_log(
        "addr_gen",
        $sformatf(
          "idx=%0d in_valid=%0b in_consume=%0b pc=%016h rob=%0d update_q=%0b update=%0b update_rob=%0d entry=%0d addr=%016h data_valid=%0b ctrl=%0b\n",
          AddrGenIdx,
          exec_packet_i.valid[AddrGenIdx],
          exec_packet_i.consume[AddrGenIdx],
          exec_packet_i.exec_packet[AddrGenIdx].src_data.pc,
          exec_packet_i.exec_packet[AddrGenIdx].rob_idx,
          update_q.valid,
          lsq_addr_update_o.valid,
          lsq_addr_update_o.rob_idx,
          lsq_addr_update_o.entry_idx,
          lsq_addr_update_o.addr,
          lsq_addr_update_o.data_valid,
          pipeline_ctrl_i.valid
        )
      );
    end
  end

endmodule

`endif
