`ifndef BACKEND_REG_READ_SV
`define BACKEND_REG_READ_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module reg_read
import core_conf_pkg::ALU_CNT;
import core_conf_pkg::MUL_CNT;
import core_conf_pkg::DIV_CNT;
import core_backend_pkg::alu_issue_packet_t;
import core_backend_pkg::mul_issue_packet_t;
import core_backend_pkg::div_issue_packet_t;
import core_backend_pkg::alu_exec_packet_t;
import core_backend_pkg::mul_exec_packet_t;
import core_backend_pkg::div_exec_packet_t;
(
  input logic clk, rst,
  // issue queue input
  input alu_issue_packet_t alu_issue_packet[ALU_CNT - 1 : 0],
  input logic alu_issue_packet_valid[ALU_CNT - 1 : 0],
  output logic alu_issue_packet_ack[ALU_CNT - 1 : 0],
  input mul_issue_packet_t mul_issue_packet[MUL_CNT - 1 : 0],
  input logic mul_issue_packet_valid[MUL_CNT - 1 : 0],
  output logic mul_issue_packet_ack[MUL_CNT - 1 : 0],
  input div_issue_packet_t div_issue_packet[DIV_CNT - 1 : 0],
  input logic div_issue_packet_valid[DIV_CNT - 1 : 0],
  output logic div_issue_packet_ack[DIV_CNT - 1 : 0],
  // functional unit output
  output logic alu_exec_valid[ALU_CNT - 1 : 0],
  output alu_exec_packet_t alu_exec_packet[ALU_CNT - 1 : 0],
  input logic alu_exec_ack[ALU_CNT - 1 : 0],
  output logic mul_exec_valid[MUL_CNT - 1 : 0],
  output mul_exec_packet_t mul_exec_packet[MUL_CNT - 1 : 0],
  input logic mul_exec_ack[MUL_CNT - 1 : 0],
  output logic div_exec_valid[DIV_CNT - 1 : 0],
  output div_exec_packet_t div_exec_packet[DIV_CNT - 1 : 0],
  input logic div_exec_ack[DIV_CNT - 1 : 0],
  // physical register file access
  output core_backend_pkg::preg_rreq_t rreq,
  input core_backend_pkg::preg_rresp_t rresp
);

alu_issue_packet_t alu_read_packet[ALU_CNT - 1 : 0];
logic alu_read_valid[ALU_CNT - 1 : 0];
mul_issue_packet_t mul_read_packet[MUL_CNT - 1 : 0];
logic mul_read_valid[MUL_CNT - 1 : 0];
div_issue_packet_t div_read_packet[DIV_CNT - 1 : 0];
logic div_read_valid[DIV_CNT - 1 : 0];

core_backend_pkg::preg_src_t req_src;
core_backend_pkg::preg_src_t resp_src;
core_backend_pkg::pdata_src_t resp_data;

always_comb begin : req_src_driver
  req_src = resp_src;
  for (int i = 0; i < ALU_CNT; i++)
    if (alu_issue_packet_valid[i])
      req_src = alu_issue_packet[i].reg_path.src;
  for (int i = 0; i < MUL_CNT; i++)
    if (mul_issue_packet_valid[i])
      req_src = mul_issue_packet[i].reg_path.src;
  for (int i = 0; i < DIV_CNT; i++)
    if (div_issue_packet_valid[i])
      req_src = div_issue_packet[i].reg_path.src;

  rreq.rs1 = req_src.rs1;
  rreq.rs2 = req_src.rs2;
end

always_comb begin : resp_src_driver
  resp_src = '0;
  for (int i = 0; i < ALU_CNT; i++)
    if (alu_read_valid[i])
      resp_src = alu_read_packet[i].reg_path.src;
  for (int i = 0; i < MUL_CNT; i++)
    if (mul_read_valid[i])
      resp_src = mul_read_packet[i].reg_path.src;
  for (int i = 0; i < DIV_CNT; i++)
    if (div_read_valid[i])
      resp_src = div_read_packet[i].reg_path.src;

  resp_data = '{
    data1: rresp.data1,
    data2: resp_src.use_imm ? resp_src.imm : rresp.data2
  };
end

always_comb begin : ack_driver
  for (int i = 0; i < ALU_CNT; i++)
    alu_issue_packet_ack[i] = alu_exec_ack[i];
  for (int i = 0; i < MUL_CNT; i++)
    mul_issue_packet_ack[i] = mul_exec_ack[i];
  for (int i = 0; i < DIV_CNT; i++)
    div_issue_packet_ack[i] = div_exec_ack[i];
end

always_ff @(posedge clk) begin : reg_read_driver
  if (rst) begin
    for (int i = 0; i < ALU_CNT; i++) begin
      alu_read_valid[i] <= 1'b0;
      alu_read_packet[i] <= '0;
      alu_exec_valid[i] <= 1'b0;
      alu_exec_packet[i] <= '0;
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      mul_read_valid[i] <= 1'b0;
      mul_read_packet[i] <= '0;
      mul_exec_valid[i] <= 1'b0;
      mul_exec_packet[i] <= '0;
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      div_read_valid[i] <= 1'b0;
      div_read_packet[i] <= '0;
      div_exec_valid[i] <= 1'b0;
      div_exec_packet[i] <= '0;
    end
  end else begin
    for (int i = 0; i < ALU_CNT; i++) begin
      if (alu_exec_ack[i]) begin
        alu_exec_valid[i] <= alu_read_valid[i];
        alu_exec_packet[i] <= '{
          src_data:           resp_data,
          dst_reg:            alu_read_packet[i].reg_path.dst,
          instr:              alu_read_packet[i].instr,
          reorder_buffer_idx: alu_read_packet[i].reorder_buffer_idx
        };
        alu_read_valid[i] <= alu_issue_packet_valid[i];
        alu_read_packet[i] <= alu_issue_packet[i];
      end
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      if (mul_exec_ack[i]) begin
        mul_exec_valid[i] <= mul_read_valid[i];
        mul_exec_packet[i] <= '{
          src_data:           resp_data,
          dst_reg:            mul_read_packet[i].reg_path.dst,
          instr:              mul_read_packet[i].instr,
          reorder_buffer_idx: mul_read_packet[i].reorder_buffer_idx
        };
        mul_read_valid[i] <= mul_issue_packet_valid[i];
        mul_read_packet[i] <= mul_issue_packet[i];
      end
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      if (div_exec_ack[i]) begin
        div_exec_valid[i] <= div_read_valid[i];
        div_exec_packet[i] <= '{
          src_data:           resp_data,
          dst_reg:            div_read_packet[i].reg_path.dst,
          instr:              div_read_packet[i].instr,
          reorder_buffer_idx: div_read_packet[i].reorder_buffer_idx
        };
        div_read_valid[i] <= div_issue_packet_valid[i];
        div_read_packet[i] <= div_issue_packet[i];
      end
    end
  end
end

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("reg_read", $sformatf(
    "rst=%0b req.rs1=%0d req.rs2=%0d resp.rs1=%0d resp.rs2=%0d use_imm=%0b imm=%016h rresp.data1=%016h rresp.data2=%016h resp.data1=%016h resp.data2=%016h\n",
    rst, req_src.rs1, req_src.rs2, resp_src.rs1, resp_src.rs2,
    resp_src.use_imm, resp_src.imm, rresp.data1, rresp.data2,
    resp_data.data1, resp_data.data2));

  for (int i = 0; i < ALU_CNT; i++)
    core_log_pkg::file_log("reg_read", $sformatf(
      "alu[%0d] issue_valid=%0b issue_ack=%0b read_accept=%0b read_accept_rob=%0d read_valid=%0b exec_valid=%0b exec_ack=%0b issue_rob=%0d read_rob=%0d exec_rob=%0d exec_data1=%016h exec_data2=%016h\n",
      i, alu_issue_packet_valid[i], alu_issue_packet_ack[i],
      alu_issue_packet_valid[i] & alu_issue_packet_ack[i],
      alu_issue_packet[i].reorder_buffer_idx,
      alu_read_valid[i], alu_exec_valid[i], alu_exec_ack[i],
      alu_issue_packet[i].reorder_buffer_idx,
      alu_read_packet[i].reorder_buffer_idx,
      alu_exec_packet[i].reorder_buffer_idx,
      alu_exec_packet[i].src_data.data1,
      alu_exec_packet[i].src_data.data2));
  for (int i = 0; i < MUL_CNT; i++)
    core_log_pkg::file_log("reg_read", $sformatf(
      "mul[%0d] issue_valid=%0b issue_ack=%0b read_accept=%0b read_accept_rob=%0d read_valid=%0b exec_valid=%0b exec_ack=%0b issue_rob=%0d read_rob=%0d exec_rob=%0d exec_data1=%016h exec_data2=%016h\n",
      i, mul_issue_packet_valid[i], mul_issue_packet_ack[i],
      mul_issue_packet_valid[i] & mul_issue_packet_ack[i],
      mul_issue_packet[i].reorder_buffer_idx,
      mul_read_valid[i], mul_exec_valid[i], mul_exec_ack[i],
      mul_issue_packet[i].reorder_buffer_idx,
      mul_read_packet[i].reorder_buffer_idx,
      mul_exec_packet[i].reorder_buffer_idx,
      mul_exec_packet[i].src_data.data1,
      mul_exec_packet[i].src_data.data2));
  for (int i = 0; i < DIV_CNT; i++)
    core_log_pkg::file_log("reg_read", $sformatf(
      "div[%0d] issue_valid=%0b issue_ack=%0b read_accept=%0b read_accept_rob=%0d read_valid=%0b exec_valid=%0b exec_ack=%0b issue_rob=%0d read_rob=%0d exec_rob=%0d exec_data1=%016h exec_data2=%016h\n",
      i, div_issue_packet_valid[i], div_issue_packet_ack[i],
      div_issue_packet_valid[i] & div_issue_packet_ack[i],
      div_issue_packet[i].reorder_buffer_idx,
      div_read_valid[i], div_exec_valid[i], div_exec_ack[i],
      div_issue_packet[i].reorder_buffer_idx,
      div_read_packet[i].reorder_buffer_idx,
      div_exec_packet[i].reorder_buffer_idx,
      div_exec_packet[i].src_data.data1,
      div_exec_packet[i].src_data.data2));
end

endmodule;

`endif
