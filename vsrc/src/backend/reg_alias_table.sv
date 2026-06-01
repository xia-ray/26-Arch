`ifndef __DISPATCH_REG_ALIAS_TABLE_SV
`define __DISPATCH_REG_ALIAS_TABLE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module reg_alias_table
import core_conf_pkg::PREG_LOG_SIZE;
import core_conf_pkg::PREG_SIZE;
import core_backend_pkg::preg_addr_t;
(
  input logic clk, rst,
  // control
  input logic regist, // whether to register the input rd
  input logic free,   // whether to free the input rd
  // status
  output logic full,
  // core register path
  input core_common_pkg::creg_path_t regist_creg_path,
  // physical register path
  output core_backend_pkg::preg_path_t regist_preg_path,
  output core_backend_pkg::preg_dst_t regist_stale_preg_dst,
  // free
  input core_backend_pkg::preg_dst_t free_preg_dst
);

localparam int CREG_SIZE = 32;
localparam int FREE_LIST_SIZE = PREG_SIZE - CREG_SIZE;
localparam int FREE_LIST_CNT_WIDTH = $clog2(FREE_LIST_SIZE + 1);
localparam int FREE_LIST_IDX_WIDTH = $clog2(FREE_LIST_SIZE);

preg_addr_t rat[CREG_SIZE - 1 : 0];
preg_addr_t free_list[FREE_LIST_SIZE - 1 : 0];
logic[FREE_LIST_IDX_WIDTH - 1 : 0] free_head, free_tail;
logic[FREE_LIST_CNT_WIDTH - 1 : 0] free_count;

logic dst_wen, free_wen, alloc_from_freed;
preg_addr_t alloc_preg;

assign dst_wen = regist && regist_creg_path.dst.wen && regist_creg_path.dst.rd != '0;
assign free_wen = free && free_preg_dst.wen && free_preg_dst.rd != '0;
assign alloc_from_freed = dst_wen && free_count == '0 && free_wen;
assign full = regist_creg_path.dst.wen && regist_creg_path.dst.rd != '0 &&
  free_count == '0 && !free_wen;
assign alloc_preg = alloc_from_freed ? free_preg_dst.rd : free_list[free_head];

always_comb begin : alias_driver
  regist_preg_path = '{
    src: '{
      rs1:      rat[regist_creg_path.src.rs1],
      rs2:      rat[regist_creg_path.src.rs2],
      use_imm:  regist_creg_path.src.use_imm,
      imm:      regist_creg_path.src.imm
    },
    dst: '{
      wen:      regist_creg_path.dst.wen && regist_creg_path.dst.rd != '0,
      rd:       alloc_preg
    }
  };
  if (!regist_preg_path.dst.wen)
    regist_preg_path.dst.rd = '0;

  regist_stale_preg_dst = '{
    wen:      regist_creg_path.dst.wen && regist_creg_path.dst.rd != '0,
    rd:       rat[regist_creg_path.dst.rd]
  };
end

always_ff @(posedge clk) begin : table_driver
  if (rst) begin
    for (int i = 0; i < CREG_SIZE; i++)
      rat[i] <= preg_addr_t'(i);
    for (int i = 0; i < FREE_LIST_SIZE; i++)
      free_list[i] <= preg_addr_t'(CREG_SIZE + i);
    free_head <= '0;
    free_tail <= '0;
    free_count <= FREE_LIST_CNT_WIDTH'(FREE_LIST_SIZE);
  end else begin
    if (dst_wen && !full)
      rat[regist_creg_path.dst.rd] <= alloc_preg;

    if (dst_wen && !full && !alloc_from_freed)
      free_head <= free_head == FREE_LIST_IDX_WIDTH'(FREE_LIST_SIZE - 1) ?
        '0 : free_head + 1'b1;

    if (free_wen && !alloc_from_freed) begin
      free_list[free_tail] <= free_preg_dst.rd;
      free_tail <= free_tail == FREE_LIST_IDX_WIDTH'(FREE_LIST_SIZE - 1) ?
        '0 : free_tail + 1'b1;
    end

    case ({free_wen && !alloc_from_freed, dst_wen && !full && !alloc_from_freed})
      2'b10: free_count <= free_count + 1'b1;
      2'b01: free_count <= free_count - 1'b1;
      default: free_count <= free_count;
    endcase
  end
end

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("rat", $sformatf(
    "rst=%0b regist=%0b free=%0b full=%0b free_head=%0d free_tail=%0d free_count=%0d alloc=%0d stale=%0d dst_wen=%0b free_wen=%0b\n",
    rst, regist, free, full, free_head, free_tail, free_count, alloc_preg,
    regist_stale_preg_dst.rd, dst_wen, free_wen));
  for (int i = 0; i < CREG_SIZE; i++)
    core_log_pkg::file_log("rat", $sformatf("map x%0d -> p%0d\n", i, rat[i]));
  for (int i = 0; i < FREE_LIST_SIZE; i++)
    core_log_pkg::file_log("rat", $sformatf("free_list[%0d]=p%0d\n", i, free_list[i]));
end

endmodule

`endif
