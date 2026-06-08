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
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::alu_lane_t;
  import core_backend_pkg::mul_lane_t;
  import core_backend_pkg::div_lane_t;
  import core_backend_pkg::lsu_lane_t;
  import core_backend_pkg::fu_lane_t;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::alu_exec_packet_t;
  import core_backend_pkg::mul_exec_packet_t;
  import core_backend_pkg::div_exec_packet_t;
  import core_backend_pkg::lsu_exec_packet_t;
(
    input logic clk_i,
    input logic rst_i,
    // issue queue input
    input issue_packet_t issue_packet_i,
    input fu_lane_t issue_packet_lane_i,
    input logic issue_packet_valid_i,
    output logic issue_packet_ack_o,
    // functional unit output
    output logic alu_exec_valid_o[ALU_CNT - 1 : 0],
    output alu_exec_packet_t alu_exec_packet_o[ALU_CNT - 1 : 0],
    input logic alu_exec_ack_i[ALU_CNT - 1 : 0],
    output logic mul_exec_valid_o[MUL_CNT - 1 : 0],
    output mul_exec_packet_t mul_exec_packet_o[MUL_CNT - 1 : 0],
    input logic mul_exec_ack_i[MUL_CNT - 1 : 0],
    output logic div_exec_valid_o[DIV_CNT - 1 : 0],
    output div_exec_packet_t div_exec_packet_o[DIV_CNT - 1 : 0],
    input logic div_exec_ack_i[DIV_CNT - 1 : 0],
    output logic lsu_exec_valid_o[LSU_CNT - 1 : 0],
    output lsu_exec_packet_t lsu_exec_packet_o[LSU_CNT - 1 : 0],
    input logic lsu_exec_ack_i[LSU_CNT - 1 : 0],
    // physical register file access
    output core_backend_pkg::preg_rreq_t rreq_o,
    input core_backend_pkg::preg_rresp_t rresp_i
);

  core_backend_pkg::preg_src_t req_src;
  core_backend_pkg::preg_src_t resp_src;
  core_backend_pkg::pdata_src_t resp_data;
  issue_packet_t read_packet;
  fu_lane_t read_lane;
  alu_lane_t alu_read_lane;
  mul_lane_t mul_read_lane;
  div_lane_t div_read_lane;
  lsu_lane_t lsu_read_lane;
  logic read_valid, read_ack;

  assign issue_packet_ack_o = !read_valid || read_ack;
  assign alu_read_lane = alu_lane_t'(read_lane);
  assign mul_read_lane = mul_lane_t'(read_lane);
  assign div_read_lane = div_lane_t'(read_lane);
  assign lsu_read_lane = lsu_lane_t'(read_lane);

  always_comb begin : read_ack_driver
    read_ack = 1'b1;
    if (read_valid) begin
      case (read_packet.instr.instr_type)
        core_common_pkg::INSTR_ALU: read_ack = alu_exec_ack_i[alu_read_lane];
        core_common_pkg::INSTR_MUL: read_ack = mul_exec_ack_i[mul_read_lane];
        core_common_pkg::INSTR_DIV: read_ack = div_exec_ack_i[div_read_lane];
        core_common_pkg::INSTR_LS: read_ack = lsu_exec_ack_i[lsu_read_lane];
        default: read_ack = 1'b1;
      endcase
    end
  end

  always_comb begin : req_src_driver
    req_src = read_packet.reg_path.src;
    if (issue_packet_valid_i && issue_packet_ack_o) req_src = issue_packet_i.reg_path.src;
    rreq_o.rs1 = req_src.rs1;
    rreq_o.rs2 = req_src.rs2;
  end

  always_comb begin : resp_src_driver
    resp_src = read_packet.reg_path.src;
    resp_data = '{
        data1: rresp_i.data1,
        data2: resp_src.use_rs2 ? rresp_i.data2 : resp_src.imm,
        imm: resp_src.imm
    };
  end

  always_comb begin : exec_driver
    for (int i = 0; i < ALU_CNT; i++) begin
      alu_exec_valid_o[i]  = 1'b0;
      alu_exec_packet_o[i] = '0;
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      mul_exec_valid_o[i]  = 1'b0;
      mul_exec_packet_o[i] = '0;
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      div_exec_valid_o[i]  = 1'b0;
      div_exec_packet_o[i] = '0;
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      lsu_exec_valid_o[i]  = 1'b0;
      lsu_exec_packet_o[i] = '0;
    end

    if (read_valid) begin
      case (read_packet.instr.instr_type)
        core_common_pkg::INSTR_ALU: begin
          alu_exec_valid_o[alu_read_lane] = 1'b1;
          alu_exec_packet_o[alu_read_lane] = '{
              src_data: resp_data,
              dst_reg: read_packet.reg_path.dst,
              instr: read_packet.instr.instr.alu_instr,
              reorder_buffer_idx: read_packet.reorder_buffer_idx
          };
        end
        core_common_pkg::INSTR_MUL: begin
          mul_exec_valid_o[mul_read_lane] = 1'b1;
          mul_exec_packet_o[mul_read_lane] = '{
              src_data: resp_data,
              dst_reg: read_packet.reg_path.dst,
              instr: read_packet.instr.instr.mul_instr,
              reorder_buffer_idx: read_packet.reorder_buffer_idx
          };
        end
        core_common_pkg::INSTR_DIV: begin
          div_exec_valid_o[div_read_lane] = 1'b1;
          div_exec_packet_o[div_read_lane] = '{
              src_data: resp_data,
              dst_reg: read_packet.reg_path.dst,
              instr: read_packet.instr.instr.div_instr,
              reorder_buffer_idx: read_packet.reorder_buffer_idx
          };
        end
        core_common_pkg::INSTR_LS: begin
          lsu_exec_valid_o[lsu_read_lane] = 1'b1;
          lsu_exec_packet_o[lsu_read_lane] = '{
              src_data: resp_data,
              dst_reg: read_packet.reg_path.dst,
              instr: read_packet.instr.instr.ls_instr,
              reorder_buffer_idx: read_packet.reorder_buffer_idx,
              lsq_idx: read_packet.lsq_idx
          };
        end
        default: begin
        end
      endcase
    end
  end

  always_ff @(posedge clk_i) begin : reg_read_driver
    if (rst_i) begin
      read_valid  <= 1'b0;
      read_packet <= '0;
      read_lane   <= '0;
    end else begin
      if (issue_packet_ack_o) begin
        read_valid  <= issue_packet_valid_i;
        read_packet <= issue_packet_i;
        read_lane   <= issue_packet_lane_i;
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("reg_read", $sformatf(
                           "rst_i=%0b issue_valid=%0b issue_ack=%0b issue_lane=%0d read_accept=%0b read_accept_rob=%0d read_valid=%0b read_ack=%0b read_lane=%0d issue_rob=%0d read_rob=%0d req.rs1=%0d req.rs2=%0d resp.rs1=%0d resp.rs2=%0d use_rs2=%0b imm=%016h rresp_i.data1=%016h rresp_i.data2=%016h resp.data1=%016h resp.data2=%016h\n",
                           rst_i,
                           issue_packet_valid_i,
                           issue_packet_ack_o,
                           issue_packet_lane_i,
                           issue_packet_valid_i & issue_packet_ack_o,
                           issue_packet_i.reorder_buffer_idx,
                           read_valid,
                           read_ack,
                           read_lane,
                           issue_packet_i.reorder_buffer_idx,
                           read_packet.reorder_buffer_idx,
                           req_src.rs1,
                           req_src.rs2,
                           resp_src.rs1,
                           resp_src.rs2,
                           resp_src.use_rs2,
                           resp_src.imm,
                           rresp_i.data1,
                           rresp_i.data2,
                           resp_data.data1,
                           resp_data.data2
                           ));

    for (int i = 0; i < ALU_CNT; i++)
    core_log_pkg::file_log("reg_read", $sformatf(
                           "alu[%0d] exec_valid=%0b exec_ack=%0b exec_rob=%0d exec_data1=%016h exec_data2=%016h\n",
                           i,
                           alu_exec_valid_o[i],
                           alu_exec_ack_i[i],
                           alu_exec_packet_o[i].reorder_buffer_idx,
                           alu_exec_packet_o[i].src_data.data1,
                           alu_exec_packet_o[i].src_data.data2
                           ));
    for (int i = 0; i < MUL_CNT; i++)
    core_log_pkg::file_log("reg_read", $sformatf(
                           "mul[%0d] exec_valid=%0b exec_ack=%0b exec_rob=%0d exec_data1=%016h exec_data2=%016h\n",
                           i,
                           mul_exec_valid_o[i],
                           mul_exec_ack_i[i],
                           mul_exec_packet_o[i].reorder_buffer_idx,
                           mul_exec_packet_o[i].src_data.data1,
                           mul_exec_packet_o[i].src_data.data2
                           ));
    for (int i = 0; i < DIV_CNT; i++)
    core_log_pkg::file_log("reg_read", $sformatf(
                           "div[%0d] exec_valid=%0b exec_ack=%0b exec_rob=%0d exec_data1=%016h exec_data2=%016h\n",
                           i,
                           div_exec_valid_o[i],
                           div_exec_ack_i[i],
                           div_exec_packet_o[i].reorder_buffer_idx,
                           div_exec_packet_o[i].src_data.data1,
                           div_exec_packet_o[i].src_data.data2
                           ));
    for (int i = 0; i < LSU_CNT; i++)
    core_log_pkg::file_log("reg_read", $sformatf(
                           "lsu[%0d] exec_valid=%0b exec_ack=%0b exec_rob=%0d exec_lsq=%0d exec_data1=%016h exec_data2=%016h\n",
                           i,
                           lsu_exec_valid_o[i],
                           lsu_exec_ack_i[i],
                           lsu_exec_packet_o[i].reorder_buffer_idx,
                           lsu_exec_packet_o[i].lsq_idx,
                           lsu_exec_packet_o[i].src_data.data1,
                           lsu_exec_packet_o[i].src_data.data2
                           ));
  end

endmodule
;

`endif
