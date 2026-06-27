`ifndef BACKEND_REG_READ_SV
`define BACKEND_REG_READ_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module reg_read
  import core_conf_pkg::ISSUE_WIDTH;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_select_packet_t;
(
    input logic clk, rst,
    iq_rr_reg.dst issue_packet_i,
    rr_alu_reg.src alu_exec_o,
    rr_mul_reg.src mul_exec_o,
    rr_div_reg.src div_exec_o,
    rr_bru_reg.src bru_exec_o,
    rr_addr_gen_reg.src addr_gen_exec_o,
    input core_backend_pkg::bypass_status_t bypass_status_i,
    prf_read.req preg_read_o
);

`ifndef SYNTHESIS
  longint unsigned perf_input_cnt;
  longint unsigned perf_consume_cnt;
  longint unsigned perf_alu_out_cnt;
  longint unsigned perf_mul_out_cnt;
  longint unsigned perf_div_out_cnt;
  longint unsigned perf_bru_out_cnt;
  longint unsigned perf_addr_gen_out_cnt;
  longint unsigned perf_ctrl_cnt;
`endif

  always_comb begin
    issue_select_packet_t select_packet;
    issue_packet_t packet;
    common::word_t data1;
    common::word_t data2;
    int lane_idx;
    logic issued[ISSUE_WIDTH];
    logic prefix_consumed;

    // default
    issue_packet_i.consume_cnt = '0;
    issue_packet_i.ctrl = 1'b0;
    issue_packet_i.ctrl_data = '0;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      preg_read_o.rs1[i] = '0;
      preg_read_o.rs2[i] = '0;
    end
    for (int i = 0; i < ALU_CNT; i++) begin
      alu_exec_o.valid[i] = 1'b0;
      alu_exec_o.exec_packet[i] = '0;
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      mul_exec_o.valid[i] = 1'b0;
      mul_exec_o.exec_packet[i] = '0;
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      div_exec_o.valid[i] = 1'b0;
      div_exec_o.exec_packet[i] = '0;
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      bru_exec_o.valid[i] = 1'b0;
      bru_exec_o.exec_packet[i] = '0;
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      addr_gen_exec_o.valid[i] = 1'b0;
      addr_gen_exec_o.exec_packet[i] = '0;
    end
    issued = '{default: 1'b0};
    prefix_consumed = 1'b1;

    // normal dataflow
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      preg_read_o.rs1[i] = issue_packet_i.issue_packet[i].packet.reg_path.src.rs1;
      preg_read_o.rs2[i] = issue_packet_i.issue_packet[i].packet.reg_path.src.rs2;
    end

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      select_packet = issue_packet_i.issue_packet[i];
      packet = select_packet.packet;
      lane_idx = int'(select_packet.lane);
      data1 = get_src_data(packet.reg_path.src.rs1, preg_read_o.data1[i]);
      data2 = packet.reg_path.src.use_rs2 ?
          get_src_data(packet.reg_path.src.rs2, preg_read_o.data2[i]) :
          packet.reg_path.src.imm;

      if (prefix_consumed && core_common_pkg::issue_size_t'(i) < issue_packet_i.valid_cnt) begin
        unique case (packet.instr.instr_type)
          core_common_pkg::INSTR_ALU: begin
            alu_exec_o.valid[lane_idx] = 1'b1;
            alu_exec_o.exec_packet[lane_idx] = make_alu_packet(packet, data1, data2);
            issued[i] = alu_exec_o.consume[lane_idx];
          end
          core_common_pkg::INSTR_MUL: begin
            mul_exec_o.valid[lane_idx] = 1'b1;
            mul_exec_o.exec_packet[lane_idx] = make_mul_packet(packet, data1, data2);
            issued[i] = mul_exec_o.consume[lane_idx];
          end
          core_common_pkg::INSTR_DIV: begin
            div_exec_o.valid[lane_idx] = 1'b1;
            div_exec_o.exec_packet[lane_idx] = make_div_packet(packet, data1, data2);
            issued[i] = div_exec_o.consume[lane_idx];
          end
          core_common_pkg::INSTR_BR: begin
            bru_exec_o.valid[lane_idx] = 1'b1;
            bru_exec_o.exec_packet[lane_idx] = make_bru_packet(packet, data1, data2);
            issued[i] = bru_exec_o.consume[lane_idx];
          end
          core_common_pkg::INSTR_LS: begin
            addr_gen_exec_o.valid[lane_idx] = 1'b1;
            addr_gen_exec_o.exec_packet[lane_idx] = make_addr_gen_packet(packet, data1, data2);
            issued[i] = addr_gen_exec_o.consume[lane_idx];
          end
          default: begin
          end
        endcase

        if (issued[i]) begin
          issue_packet_i.consume_cnt++;
        end else begin
          prefix_consumed = 1'b0;
        end
      end
    end

    // control overwrite
    for (int i = 0; i < ALU_CNT; i++) begin
      if (alu_exec_o.ctrl[i]) begin
        issue_packet_i.ctrl = 1'b1;
        issue_packet_i.ctrl_data = alu_exec_o.ctrl_data[i];
      end
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      if (mul_exec_o.ctrl[i]) begin
        issue_packet_i.ctrl = 1'b1;
        issue_packet_i.ctrl_data = mul_exec_o.ctrl_data[i];
      end
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      if (div_exec_o.ctrl[i]) begin
        issue_packet_i.ctrl = 1'b1;
        issue_packet_i.ctrl_data = div_exec_o.ctrl_data[i];
      end
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      if (bru_exec_o.ctrl[i]) begin
        issue_packet_i.ctrl = 1'b1;
        issue_packet_i.ctrl_data = bru_exec_o.ctrl_data[i];
      end
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      if (addr_gen_exec_o.ctrl[i]) begin
        issue_packet_i.ctrl = 1'b1;
        issue_packet_i.ctrl_data = addr_gen_exec_o.ctrl_data[i];
      end
    end
    if (issue_packet_i.ctrl) begin
      for (int i = 0; i < ALU_CNT; i++) begin
        if (alu_exec_o.valid[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(
              issue_packet_i.ctrl_data, alu_exec_o.exec_packet[i].instr_mask)) begin
            alu_exec_o.valid[i] = 1'b0;
            alu_exec_o.exec_packet[i] = '0;
          end else begin
            alu_exec_o.exec_packet[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(
                  issue_packet_i.ctrl_data, alu_exec_o.exec_packet[i].instr_mask
                );
          end
        end
      end
      for (int i = 0; i < MUL_CNT; i++) begin
        if (mul_exec_o.valid[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(
              issue_packet_i.ctrl_data, mul_exec_o.exec_packet[i].instr_mask)) begin
            mul_exec_o.valid[i] = 1'b0;
            mul_exec_o.exec_packet[i] = '0;
          end else begin
            mul_exec_o.exec_packet[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(
                  issue_packet_i.ctrl_data, mul_exec_o.exec_packet[i].instr_mask
                );
          end
        end
      end
      for (int i = 0; i < DIV_CNT; i++) begin
        if (div_exec_o.valid[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(
              issue_packet_i.ctrl_data, div_exec_o.exec_packet[i].instr_mask)) begin
            div_exec_o.valid[i] = 1'b0;
            div_exec_o.exec_packet[i] = '0;
          end else begin
            div_exec_o.exec_packet[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(
                  issue_packet_i.ctrl_data, div_exec_o.exec_packet[i].instr_mask
                );
          end
        end
      end
      for (int i = 0; i < BRU_CNT; i++) begin
        if (bru_exec_o.valid[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(
              issue_packet_i.ctrl_data, bru_exec_o.exec_packet[i].instr_mask)) begin
            bru_exec_o.valid[i] = 1'b0;
            bru_exec_o.exec_packet[i] = '0;
          end else begin
            bru_exec_o.exec_packet[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(
                  issue_packet_i.ctrl_data, bru_exec_o.exec_packet[i].instr_mask
                );
          end
        end
      end
      for (int i = 0; i < LSU_CNT; i++) begin
        if (addr_gen_exec_o.valid[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(
              issue_packet_i.ctrl_data, addr_gen_exec_o.exec_packet[i].instr_mask)) begin
            addr_gen_exec_o.valid[i] = 1'b0;
            addr_gen_exec_o.exec_packet[i] = '0;
          end else begin
            addr_gen_exec_o.exec_packet[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(
                  issue_packet_i.ctrl_data, addr_gen_exec_o.exec_packet[i].instr_mask
                );
          end
        end
      end
    end
  end

  function automatic core_backend_pkg::pdata_src_t make_src_data(
    input issue_packet_t packet,
    input common::word_t data1,
    input common::word_t data2
  );
    return '{data1: data1, data2: data2, imm: packet.reg_path.src.imm, pc: packet.pc};
  endfunction

  function automatic common::word_t get_src_data(
    input core_backend_pkg::preg_addr_t rs,
    input common::word_t prf_data
  );
    if (rs != '0 && bypass_status_i.valid[rs]) begin
      return bypass_status_i.data[rs];
    end
    return prf_data;
  endfunction

  function automatic core_backend_pkg::alu_exec_packet_t make_alu_packet(
    input issue_packet_t packet,
    input common::word_t data1,
    input common::word_t data2
  );
    return '{
      src_data: make_src_data(packet, data1, data2),
      dst_reg: packet.reg_path.dst,
      instr: packet.instr.instr.alu_instr,
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic core_backend_pkg::mul_exec_packet_t make_mul_packet(
    input issue_packet_t packet,
    input common::word_t data1,
    input common::word_t data2
  );
    return '{
      src_data: make_src_data(packet, data1, data2),
      dst_reg: packet.reg_path.dst,
      instr: packet.instr.instr.mul_instr,
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic core_backend_pkg::div_exec_packet_t make_div_packet(
    input issue_packet_t packet,
    input common::word_t data1,
    input common::word_t data2
  );
    return '{
      src_data: make_src_data(packet, data1, data2),
      dst_reg: packet.reg_path.dst,
      instr: packet.instr.instr.div_instr,
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic core_backend_pkg::bru_exec_packet_t make_bru_packet(
    input issue_packet_t packet,
    input common::word_t data1,
    input common::word_t data2
  );
    return '{
      src_data: make_src_data(packet, data1, data2),
      dst_reg: packet.reg_path.dst,
      instr: packet.instr.instr.br_instr,
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask,
      spec_mask: packet.spec_mask
    };
  endfunction

  function automatic core_backend_pkg::addr_gen_exec_packet_t make_addr_gen_packet(
    input issue_packet_t packet,
    input common::word_t data1,
    input common::word_t data2
  );
    return '{
      src_data: make_src_data(packet, data1, data2),
      dst_reg: packet.reg_path.dst,
      instr: packet.instr.instr.ls_instr,
      rob_idx: packet.rob_idx,
      lsq_idx: packet.lsq_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    int unsigned alu_out_cnt;
    int unsigned mul_out_cnt;
    int unsigned div_out_cnt;
    int unsigned bru_out_cnt;
    int unsigned addr_gen_out_cnt;

    alu_out_cnt = 0;
    mul_out_cnt = 0;
    div_out_cnt = 0;
    bru_out_cnt = 0;
    addr_gen_out_cnt = 0;
    for (int i = 0; i < ALU_CNT; i++) alu_out_cnt += int'(alu_exec_o.valid[i]);
    for (int i = 0; i < MUL_CNT; i++) mul_out_cnt += int'(mul_exec_o.valid[i]);
    for (int i = 0; i < DIV_CNT; i++) div_out_cnt += int'(div_exec_o.valid[i]);
    for (int i = 0; i < BRU_CNT; i++) bru_out_cnt += int'(bru_exec_o.valid[i]);
    for (int i = 0; i < LSU_CNT; i++) addr_gen_out_cnt += int'(addr_gen_exec_o.valid[i]);

    if (rst) begin
      perf_input_cnt <= '0;
      perf_consume_cnt <= '0;
      perf_alu_out_cnt <= '0;
      perf_mul_out_cnt <= '0;
      perf_div_out_cnt <= '0;
      perf_bru_out_cnt <= '0;
      perf_addr_gen_out_cnt <= '0;
      perf_ctrl_cnt <= '0;
    end else begin
      perf_input_cnt <= perf_input_cnt + longint'(issue_packet_i.valid_cnt);
      perf_consume_cnt <= perf_consume_cnt + longint'(issue_packet_i.consume_cnt);
      perf_alu_out_cnt <= perf_alu_out_cnt + longint'(alu_out_cnt);
      perf_mul_out_cnt <= perf_mul_out_cnt + longint'(mul_out_cnt);
      perf_div_out_cnt <= perf_div_out_cnt + longint'(div_out_cnt);
      perf_bru_out_cnt <= perf_bru_out_cnt + longint'(bru_out_cnt);
      perf_addr_gen_out_cnt <= perf_addr_gen_out_cnt + longint'(addr_gen_out_cnt);
      perf_ctrl_cnt <= perf_ctrl_cnt + longint'(issue_packet_i.ctrl);
    end
  end
`endif

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "inputs=%0d consumed=%0d alu_out=%0d mul_out=%0d div_out=%0d bru_out=%0d addr_gen_out=%0d ctrl_cnt=%0d in_cnt=%0d consume=%0d alu0=%0b mul0=%0b div0=%0b bru0=%0b addr_gen0=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_input_cnt,
          perf_consume_cnt,
          perf_alu_out_cnt,
          perf_mul_out_cnt,
          perf_div_out_cnt,
          perf_bru_out_cnt,
          perf_addr_gen_out_cnt,
          perf_ctrl_cnt,
`else
          0, 0, 0, 0, 0, 0, 0, 0,
`endif
          issue_packet_i.valid_cnt,
          issue_packet_i.consume_cnt,
          alu_exec_o.valid[0],
          mul_exec_o.valid[0],
          div_exec_o.valid[0],
          bru_exec_o.valid[0],
          addr_gen_exec_o.valid[0],
          issue_packet_i.ctrl
        )
      );
      core_log_pkg::file_log(
        "reg_read",
        $sformatf(
          "in_cnt=%0d consume=%0d pc0=%016h rob0=%0d type0=%0d mask0=%b spec0=%b alu_valid0=%0b mul_valid0=%0b div_valid0=%0b bru_valid0=%0b addr_gen_valid0=%0b ctrl=%0b rs1_0=%0d rs2_0=%0d data1_0=%016h data2_0=%016h\n",
          issue_packet_i.valid_cnt,
          issue_packet_i.consume_cnt,
          issue_packet_i.issue_packet[0].packet.pc,
          issue_packet_i.issue_packet[0].packet.rob_idx,
          issue_packet_i.issue_packet[0].packet.instr.instr_type,
          issue_packet_i.issue_packet[0].packet.instr_mask,
          issue_packet_i.issue_packet[0].packet.spec_mask,
          alu_exec_o.valid[0],
          mul_exec_o.valid[0],
          div_exec_o.valid[0],
          bru_exec_o.valid[0],
          addr_gen_exec_o.valid[0],
          issue_packet_i.ctrl,
          preg_read_o.rs1[0],
          preg_read_o.rs2[0],
          preg_read_o.data1[0],
          preg_read_o.data2[0]
        )
      );
    end
  end

endmodule

`endif
