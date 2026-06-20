`ifndef BACKEND_REG_READ_SV
`define BACKEND_REG_READ_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/interface.sv"

module reg_read
  import core_conf_pkg::ISSUE_WIDTH;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_select_packet_t;
(
    input logic clk, rst,
    iq_rr_reg.dst issue_packet_i,
    rr_alu_reg.src alu_exec_o[ALU_CNT - 1 : 0],
    rr_mul_reg.src mul_exec_o[MUL_CNT - 1 : 0],
    rr_div_reg.src div_exec_o[DIV_CNT - 1 : 0],
    rr_bru_reg.src bru_exec_o[BRU_CNT - 1 : 0],
    prf_read.req preg_read_o[ISSUE_WIDTH]
);

  `UNUSED_OK({clk, rst});

  always_comb begin
    issue_select_packet_t select_packet;
    issue_packet_t packet;
    common::word_t data1;
    common::word_t data2;
    core_backend_pkg::fu_lane_t lane;
    logic issued;

    // default
    issue_packet_i.consume_cnt = '0;
    issue_packet_i.ctrl = 1'b0;
    issue_packet_i.ctrl_data = '0;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      preg_read_o[i].rs1 = '0;
      preg_read_o[i].rs2 = '0;
    end
    for (int i = 0; i < ALU_CNT; i++) begin
      alu_exec_o[i].valid = 1'b0;
      alu_exec_o[i].exec_packet = '0;
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      mul_exec_o[i].valid = 1'b0;
      mul_exec_o[i].exec_packet = '0;
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      div_exec_o[i].valid = 1'b0;
      div_exec_o[i].exec_packet = '0;
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      bru_exec_o[i].valid = 1'b0;
      bru_exec_o[i].exec_packet = '0;
    end
    issued = 1'b0;

    // normal dataflow
    select_packet = issue_packet_i.issue_packet[0];
    packet = select_packet.packet;
    lane = select_packet.lane;
    data1 = preg_read_o[0].data1;
    data2 = packet.reg_path.src.use_rs2 ? preg_read_o[0].data2 : packet.reg_path.src.imm;

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      preg_read_o[i].rs1 = issue_packet_i.issue_packet[i].packet.reg_path.src.rs1;
      preg_read_o[i].rs2 = issue_packet_i.issue_packet[i].packet.reg_path.src.rs2;
    end

    if (issue_packet_i.valid_cnt != '0) begin
      unique case (packet.instr.instr_type)
        core_common_pkg::INSTR_ALU: begin
          alu_exec_o[lane].valid = 1'b1;
          alu_exec_o[lane].exec_packet = make_alu_packet(packet, data1, data2);
          issued = alu_exec_o[lane].consume;
        end
        core_common_pkg::INSTR_MUL: begin
          mul_exec_o[lane].valid = 1'b1;
          mul_exec_o[lane].exec_packet = make_mul_packet(packet, data1, data2);
          issued = mul_exec_o[lane].consume;
        end
        core_common_pkg::INSTR_DIV: begin
          div_exec_o[lane].valid = 1'b1;
          div_exec_o[lane].exec_packet = make_div_packet(packet, data1, data2);
          issued = div_exec_o[lane].consume;
        end
        core_common_pkg::INSTR_BR: begin
          bru_exec_o[lane].valid = 1'b1;
          bru_exec_o[lane].exec_packet = make_bru_packet(packet, data1, data2);
          issued = bru_exec_o[lane].consume;
        end
        default: begin
        end
      endcase
    end

    if (issued) begin
      issue_packet_i.consume_cnt = core_common_pkg::issue_size_t'(1);
    end

    // control overwrite
    for (int i = 0; i < ALU_CNT; i++) begin
      if (alu_exec_o[i].ctrl) begin
        issue_packet_i.ctrl = 1'b1;
        issue_packet_i.ctrl_data = alu_exec_o[i].ctrl_data;
      end
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      if (mul_exec_o[i].ctrl) begin
        issue_packet_i.ctrl = 1'b1;
        issue_packet_i.ctrl_data = mul_exec_o[i].ctrl_data;
      end
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      if (div_exec_o[i].ctrl) begin
        issue_packet_i.ctrl = 1'b1;
        issue_packet_i.ctrl_data = div_exec_o[i].ctrl_data;
      end
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      if (bru_exec_o[i].ctrl) begin
        issue_packet_i.ctrl = 1'b1;
        issue_packet_i.ctrl_data = bru_exec_o[i].ctrl_data;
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

endmodule

`endif
