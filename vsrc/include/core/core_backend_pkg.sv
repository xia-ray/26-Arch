`ifndef CORE_CORE_BACKEND_PKG_SV
`define CORE_CORE_BACKEND_PKG_SV

`include "include/core/core_common_pkg.sv"
`include "include/core/core_conf_pkg.sv"

package core_backend_pkg;

  /* Trivial Types */
  typedef logic [core_conf_pkg::PREG_LOG_SIZE - 1:0] preg_addr_t;
  typedef logic [core_conf_pkg::ROB_LOG_SIZE - 1:0] reorder_buffer_idx_t;
  typedef logic [core_conf_pkg::LSQ_LOG_SIZE - 1 : 0] lsq_idx_t;
  localparam int ALU_LANE_WIDTH = core_conf_pkg::ALU_CNT <= 1 ? 1 : $clog2(core_conf_pkg::ALU_CNT);
  localparam int MUL_LANE_WIDTH = core_conf_pkg::MUL_CNT <= 1 ? 1 : $clog2(core_conf_pkg::MUL_CNT);
  localparam int DIV_LANE_WIDTH = core_conf_pkg::DIV_CNT <= 1 ? 1 : $clog2(core_conf_pkg::DIV_CNT);
  localparam int BRU_LANE_WIDTH = core_conf_pkg::BRU_CNT <= 1 ? 1 : $clog2(core_conf_pkg::BRU_CNT);
  localparam int LSU_LANE_WIDTH = core_conf_pkg::LSU_CNT <= 1 ? 1 : $clog2(core_conf_pkg::LSU_CNT);
  localparam int FU_MAX_CNT =
  core_conf_pkg::ALU_CNT > core_conf_pkg::MUL_CNT ?
    (core_conf_pkg::ALU_CNT > core_conf_pkg::DIV_CNT ?
      core_conf_pkg::ALU_CNT : core_conf_pkg::DIV_CNT) :
    (core_conf_pkg::MUL_CNT > core_conf_pkg::DIV_CNT ?
      core_conf_pkg::MUL_CNT : core_conf_pkg::DIV_CNT);
  localparam int FU_LANE_WIDTH = FU_MAX_CNT <= 1 ? 1 : $clog2(FU_MAX_CNT);
  typedef logic [ALU_LANE_WIDTH - 1 : 0] alu_lane_t;
  typedef logic [MUL_LANE_WIDTH - 1 : 0] mul_lane_t;
  typedef logic [DIV_LANE_WIDTH - 1 : 0] div_lane_t;
  typedef logic [BRU_LANE_WIDTH - 1 : 0] bru_lane_t;
  typedef logic [LSU_LANE_WIDTH - 1 : 0] lsu_lane_t;
  typedef logic [FU_LANE_WIDTH - 1 : 0] fu_lane_t;

  /* Physical Register & Data Path */
  typedef struct packed {
    preg_addr_t rs1, rs2;
    logic use_rs2;
    common::word_t imm;
  } preg_src_t;
  typedef struct packed {
    logic wen;
    preg_addr_t rd;
  } preg_dst_t;
  typedef struct packed {
    preg_src_t src;
    preg_dst_t dst;
  } preg_path_t;
  typedef struct packed {common::word_t data1, data2, imm;} pdata_src_t;
  typedef common::word_t pdata_dst_t;

  /* Issue Packet */
  typedef struct packed {
    preg_path_t reg_path;
    logic rs1_ready, rs2_ready;
    core_common_pkg::generic_instr_t instr;
    reorder_buffer_idx_t reorder_buffer_idx;
    lsq_idx_t lsq_idx;
  } issue_packet_t;

  /* Functional Unit Issue Packets */
  typedef struct packed {
    preg_path_t reg_path;
    core_common_pkg::alu_instr_t instr;
    reorder_buffer_idx_t reorder_buffer_idx;
  } alu_issue_packet_t;
  typedef struct packed {
    preg_path_t reg_path;
    core_common_pkg::mul_instr_t instr;
    reorder_buffer_idx_t reorder_buffer_idx;
  } mul_issue_packet_t;
  typedef struct packed {
    preg_path_t reg_path;
    core_common_pkg::div_instr_t instr;
    reorder_buffer_idx_t reorder_buffer_idx;
  } div_issue_packet_t;

  /* Execution Packet */
  typedef struct packed {
    pdata_src_t src_data;
    preg_dst_t dst_reg;
    core_common_pkg::alu_instr_t instr;
    reorder_buffer_idx_t reorder_buffer_idx;
  } alu_exec_packet_t;
  typedef struct packed {
    pdata_src_t src_data;
    preg_dst_t dst_reg;
    core_common_pkg::mul_instr_t instr;
    reorder_buffer_idx_t reorder_buffer_idx;
  } mul_exec_packet_t;
  typedef struct packed {
    pdata_src_t src_data;
    preg_dst_t dst_reg;
    core_common_pkg::div_instr_t instr;
    reorder_buffer_idx_t reorder_buffer_idx;
  } div_exec_packet_t;
  typedef struct packed {
    pdata_src_t src_data;
    preg_dst_t dst_reg;
    core_common_pkg::ls_instr_t instr;
    reorder_buffer_idx_t reorder_buffer_idx;
    lsq_idx_t lsq_idx;
  } lsu_exec_packet_t;
  typedef struct packed {
    pdata_src_t src_data;
    core_common_pkg::br_instr_e instr;
    reorder_buffer_idx_t reorder_buffer_idx;
  } bru_exec_packet_t;

  /* Completion Packet */
  typedef struct packed {
    preg_dst_t dst_reg;
    pdata_dst_t dst_data;
    reorder_buffer_idx_t reorder_buffer_idx;
  } completion_packet_t;

  /* Physical Register File */
  /* Status */
  typedef struct packed {logic valid;} preg_status_t[core_conf_pkg::PREG_SIZE-1 : 0];
  /* Read Request */
  typedef struct packed {preg_addr_t rs1, rs2;} preg_rreq_t;
  typedef struct packed {common::word_t data1, data2;} preg_rresp_t;
  /* Write Request */
  typedef struct packed {
    logic en;
    preg_addr_t rd;
    common::word_t data;
  } preg_wreq_t;
  /* Free Request */
  typedef struct packed {
    logic en;
    preg_addr_t addr;
  } preg_freq_t;

  /* Reorder Buffer */
  typedef struct packed {
    logic complete;
    core_common_pkg::instr_word_t instr_word;
    common::addr_t pc;
    core_common_pkg::creg_dst_t creg_dst;
    preg_dst_t preg_dst;
    preg_dst_t stale_preg_dst;
    core_backend_pkg::pdata_dst_t dst_data;
    logic is_ls;
  } reorder_buffer_entry_t;

  /* Issue Queue */
  typedef core_backend_pkg::reorder_buffer_idx_t issue_queue_order_t;
  typedef struct packed {
    logic valid;
    core_backend_pkg::issue_packet_t packet;
  } issue_queue_entry_t;
  typedef struct packed {
    core_backend_pkg::issue_packet_t packet;
    fu_lane_t lane;
  } issue_select_packet_t;

  /* Register Alias Table */
  typedef struct packed {
    core_backend_pkg::preg_path_t preg_path;
    core_backend_pkg::preg_dst_t  stale_preg_dst;
  } rat_dispatch_resp_t;

  /* Reorder Buffer */
  typedef struct packed {
    core_common_pkg::instr_word_t instr_word;
    common::addr_t pc;
    core_common_pkg::creg_dst_t creg_dst;
    core_backend_pkg::preg_dst_t preg_dst;
    core_backend_pkg::preg_dst_t stale_preg_dst;
    logic is_ls;
  } rob_regist_req_t;
  typedef struct packed {logic consume;} rob_head_req_t;
  typedef struct packed {
    reorder_buffer_idx_t   idx;
    reorder_buffer_entry_t entry;
  } rob_head_resp_t;

  /* Load Store Queue */
  typedef struct packed {
    core_common_pkg::ls_type_e ls_type;
    common::msize_t size;
    common::strobe_t strobe;
    logic sync;  // whether the data field holds the correct data at the addr field
    common::addr_t addr;
    common::word_t data;
    reorder_buffer_idx_t rob_idx;  // for chronological ordering
  } lsq_entry_t;
  typedef struct packed {
    lsq_idx_t entry_idx;
    common::addr_t addr;
    common::strobe_t strobe;
    common::word_t data;
  } lsq_sync_req_t;
  typedef struct packed {
    common::addr_t addr;
    common::msize_t size;
    lsq_idx_t idx;
  } lsq_fwd_req_t;
  typedef struct packed {reorder_buffer_idx_t rob_idx;} lsq_head_req_t;
  typedef common::word_t lsq_fwd_resp_t;
  typedef struct packed {
    core_common_pkg::ls_instr_t instr;
    reorder_buffer_idx_t rob_idx;
  } lsq_regist_req_t;

  /* Memory Adapter */
  typedef struct packed {
    common::msize_t size;
    common::addr_t  addr;
  } mem_adapter_rreq_t;
  typedef common::word_t mem_adapter_rresp_t;
  typedef struct packed {
    common::msize_t  size;
    common::strobe_t strobe;
    common::addr_t   addr;
    common::word_t   data;
  } mem_adapter_wreq_t;
  typedef logic mem_adapter_wresp_t;

  /* Core Register File */
  typedef struct packed {
    logic en;
    common::creg_addr_t rd;
    common::word_t data;
  } creg_wreq_t;

endpackage

`endif
