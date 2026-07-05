`ifndef CORE_CORE_BACKEND_PKG_SV
`define CORE_CORE_BACKEND_PKG_SV

`ifdef VERILATOR
`include "include/core/core_common_pkg.sv"
`include "include/core/core_conf_pkg.sv"
`endif

package core_backend_pkg;

  /* Trivial Types */
  typedef logic [core_conf_pkg::PREG_LOG_SIZE - 1:0] preg_addr_t;
  typedef logic [core_conf_pkg::ROB_LOG_SIZE - 1 : 0] rob_idx_t;
  typedef logic [core_conf_pkg::ROB_LOG_SIZE : 0] rob_size_t;
  typedef logic [core_conf_pkg::ROB_LOG_SIZE : 0] rob_ptr_t;
  typedef logic [core_conf_pkg::LSQ_LOG_SIZE - 1 : 0] lsq_idx_t;
  typedef logic [core_conf_pkg::LSQ_LOG_SIZE : 0] lsq_size_t;
  typedef logic [core_conf_pkg::LSQ_LOG_SIZE : 0] lsq_ptr_t;
  typedef logic [core_conf_pkg::SPEC_EXEC_DEPTH - 1 : 0] spec_mask_t;
  localparam int ALU_LANE_WIDTH = core_conf_pkg::ALU_CNT <= 1 ? 1 : $clog2(core_conf_pkg::ALU_CNT);
  localparam int MUL_LANE_WIDTH = core_conf_pkg::MUL_CNT <= 1 ? 1 : $clog2(core_conf_pkg::MUL_CNT);
  localparam int DIV_LANE_WIDTH = core_conf_pkg::DIV_CNT <= 1 ? 1 : $clog2(core_conf_pkg::DIV_CNT);
  localparam int BRU_LANE_WIDTH = core_conf_pkg::BRU_CNT <= 1 ? 1 : $clog2(core_conf_pkg::BRU_CNT);
  localparam int LSU_LANE_WIDTH = core_conf_pkg::LSU_CNT <= 1 ? 1 : $clog2(core_conf_pkg::LSU_CNT);
  localparam int FU_MAX_CNT =
  core_conf_pkg::ALU_CNT > core_conf_pkg::MUL_CNT ?
    (core_conf_pkg::ALU_CNT > core_conf_pkg::DIV_CNT ?
      (core_conf_pkg::ALU_CNT > core_conf_pkg::BRU_CNT ?
        (core_conf_pkg::ALU_CNT > core_conf_pkg::LSU_CNT ?
          core_conf_pkg::ALU_CNT : core_conf_pkg::LSU_CNT) :
        (core_conf_pkg::BRU_CNT > core_conf_pkg::LSU_CNT ?
          core_conf_pkg::BRU_CNT : core_conf_pkg::LSU_CNT)) :
      (core_conf_pkg::DIV_CNT > core_conf_pkg::BRU_CNT ?
        (core_conf_pkg::DIV_CNT > core_conf_pkg::LSU_CNT ?
          core_conf_pkg::DIV_CNT : core_conf_pkg::LSU_CNT) :
        (core_conf_pkg::BRU_CNT > core_conf_pkg::LSU_CNT ?
          core_conf_pkg::BRU_CNT : core_conf_pkg::LSU_CNT))) :
    (core_conf_pkg::MUL_CNT > core_conf_pkg::DIV_CNT ?
      (core_conf_pkg::MUL_CNT > core_conf_pkg::BRU_CNT ?
        (core_conf_pkg::MUL_CNT > core_conf_pkg::LSU_CNT ?
          core_conf_pkg::MUL_CNT : core_conf_pkg::LSU_CNT) :
        (core_conf_pkg::BRU_CNT > core_conf_pkg::LSU_CNT ?
          core_conf_pkg::BRU_CNT : core_conf_pkg::LSU_CNT)) :
      (core_conf_pkg::DIV_CNT > core_conf_pkg::BRU_CNT ?
        (core_conf_pkg::DIV_CNT > core_conf_pkg::LSU_CNT ?
          core_conf_pkg::DIV_CNT : core_conf_pkg::LSU_CNT) :
        (core_conf_pkg::BRU_CNT > core_conf_pkg::LSU_CNT ?
          core_conf_pkg::BRU_CNT : core_conf_pkg::LSU_CNT)));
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
  typedef struct packed {common::word_t data1, data2, imm, pc;} pdata_src_t;
  typedef common::word_t pdata_dst_t;

  /* Issue Packet */
  typedef struct packed {
    preg_path_t reg_path;
    core_common_pkg::generic_instr_t instr;
    common::word_t pc;
    rob_idx_t rob_idx;
    lsq_idx_t lsq_idx;
    spec_mask_t instr_mask;
    spec_mask_t spec_mask;
  } issue_packet_t;

  /* Functional Unit Issue Packets */
  typedef struct packed {
    preg_path_t reg_path;
    core_common_pkg::alu_instr_t instr;
    rob_idx_t rob_idx;
    spec_mask_t instr_mask;
  } alu_issue_packet_t;
  typedef struct packed {
    preg_path_t reg_path;
    core_common_pkg::mul_instr_t instr;
    rob_idx_t rob_idx;
    spec_mask_t instr_mask;
  } mul_issue_packet_t;
  typedef struct packed {
    preg_path_t reg_path;
    core_common_pkg::div_instr_t instr;
    rob_idx_t rob_idx;
    spec_mask_t instr_mask;
  } div_issue_packet_t;

  /* Execution Packet */
  typedef struct packed {
    pdata_src_t src_data;
    preg_dst_t dst_reg;
    core_common_pkg::alu_instr_t instr;
    rob_idx_t rob_idx;
    spec_mask_t instr_mask;
  } alu_exec_packet_t;
  typedef struct packed {
    pdata_src_t src_data;
    preg_dst_t dst_reg;
    core_common_pkg::mul_instr_t instr;
    rob_idx_t rob_idx;
    spec_mask_t instr_mask;
  } mul_exec_packet_t;
  typedef struct packed {
    pdata_src_t src_data;
    preg_dst_t dst_reg;
    core_common_pkg::div_instr_t instr;
    rob_idx_t rob_idx;
    spec_mask_t instr_mask;
  } div_exec_packet_t;
  typedef struct packed {
    common::addr_t addr;
    common::word_t store_data;
    preg_dst_t dst_reg;
    core_common_pkg::ls_instr_t instr;
    rob_idx_t rob_idx;
    lsq_idx_t lsq_idx;
    spec_mask_t instr_mask;
  } lsu_exec_packet_t;
  typedef struct packed {
    pdata_src_t src_data;
    preg_dst_t dst_reg;
    core_common_pkg::ls_instr_t instr;
    rob_idx_t rob_idx;
    lsq_idx_t lsq_idx;
    spec_mask_t instr_mask;
  } addr_gen_exec_packet_t;
  typedef struct packed {
    pdata_src_t src_data;
    preg_dst_t dst_reg;
    core_common_pkg::br_instr_t instr;
    rob_idx_t rob_idx;
    spec_mask_t instr_mask;
    spec_mask_t spec_mask;
  } bru_exec_packet_t;

  /* Completion Packet */
  typedef struct packed {
    preg_dst_t dst_reg;
    pdata_dst_t dst_data;
    rob_idx_t rob_idx;
    spec_mask_t instr_mask;
  } completion_packet_t;

  /* Physical Register File */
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
    rob_idx_t idx;
    logic complete;
    core_common_pkg::instr_word_t instr_word;
    core_common_pkg::instr_word_t fuse_head_instr_word;
    common::addr_t pc;
    core_common_pkg::fuse_cnt_t fuse_cnt;
    core_common_pkg::creg_dst_t creg_dst;
    preg_dst_t preg_dst;
    preg_dst_t stale_preg_dst;
    core_backend_pkg::pdata_dst_t dst_data;
    spec_mask_t instr_mask;
    logic is_ls;
  } rob_entry_t;

  /* Register Read */
  typedef struct packed {
    logic valid;
    logic rs1_ready;
    logic rs2_ready;
    logic rs1_data_valid;
    logic rs2_data_valid;
    common::word_t rs1_data;
    common::word_t rs2_data;
    core_backend_pkg::issue_packet_t packet;
  } rr_iq_packet_t;

  /* Issue Queue */
  typedef core_backend_pkg::rob_idx_t issue_queue_order_t;
  localparam int ISSUE_QUEUE_IDX_WIDTH =
      core_conf_pkg::ISSUE_QUEUE_SIZE <= 1 ? 1 : $clog2(core_conf_pkg::ISSUE_QUEUE_SIZE);
  typedef logic [ISSUE_QUEUE_IDX_WIDTH - 1 : 0] issue_queue_idx_t;
  typedef rr_iq_packet_t issue_queue_entry_t;
  typedef struct packed {
    logic valid;
    issue_queue_idx_t idx;
    fu_lane_t lane;
  } issue_queue_select_t;

  /* Register Alias Table */
  localparam int CREG_SIZE = 32;
  localparam int FREE_LIST_SIZE = core_conf_pkg::PREG_SIZE - CREG_SIZE;
  localparam int FREE_LIST_CNT_WIDTH = $clog2(FREE_LIST_SIZE + 1);
  localparam int FREE_LIST_IDX_WIDTH = FREE_LIST_CNT_WIDTH;
  localparam int FREE_LIST_STORAGE_SIZE = 1 << FREE_LIST_IDX_WIDTH;
  typedef struct packed {
    core_backend_pkg::preg_path_t preg_path;
    core_backend_pkg::preg_dst_t  stale_preg_dst;
  } rat_dispatch_resp_t;
  typedef struct {
    preg_addr_t rat[CREG_SIZE - 1 : 0];
    preg_addr_t free_list[FREE_LIST_STORAGE_SIZE - 1 : 0];
    logic [FREE_LIST_CNT_WIDTH - 1 : 0] free_head, free_tail;
  } rat_state_t;

  /* Reorder Buffer */
  typedef struct packed {logic consume;} rob_head_req_t;
  typedef struct packed {
    rob_idx_t   idx;
    rob_entry_t entry;
  } rob_head_resp_t;

  /* Load Store Queue */
  typedef struct packed {
    logic valid;
    core_common_pkg::ls_type_e ls_type;
    common::msize_t size;
    common::strobe_t strobe;
    logic addr_valid;
    logic data_valid;
    logic issued;
    logic possible_hazard;
    common::addr_t addr;
    common::word_t data;
    preg_dst_t dst_reg;
    core_common_pkg::ls_instr_t instr;
    spec_mask_t instr_mask;
    rob_idx_t rob_idx;  // for chronological ordering
  } lsq_entry_t;
  typedef struct packed {
    lsq_idx_t entry_idx;
    common::addr_t addr;
    common::strobe_t strobe;
    common::word_t data;
    logic addr_sync;
    logic data_sync;
  } lsq_sync_req_t;
  typedef struct packed {
    logic addr_ready;
    logic possible_hazard;
    common::addr_t addr;
    common::word_t store_data;
  } lsq_issue_status_t;
  typedef struct packed {
    common::addr_t addr;
    common::msize_t size;
    lsq_idx_t idx;
  } lsq_fwd_req_t;
  typedef struct packed {
    logic hit;
    common::word_t data;
  } lsq_fwd_resp_t;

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

  /* Bypass */
  typedef struct packed {
    common::word_t data;
    preg_addr_t rd;
    spec_mask_t spec_mask;
  } bypass_emit_t;
  typedef struct {
    logic[core_conf_pkg::PREG_SIZE - 1 : 0] valid;
    common::word_t data[core_conf_pkg::PREG_SIZE - 1 : 0];
  } bypass_status_t;

  /* Core Register File */
  typedef struct packed {
    logic en;
    common::creg_addr_t rd;
    common::word_t data;
  } creg_wreq_t;

  /* Branch Packet */
  typedef struct packed {
    logic pred_correct;
    logic take_branch;
    logic is_call, is_ret;
    common::addr_t origin, target;
    spec_mask_t spec_mask;
    spec_mask_t instr_mask; // speculative masking of the current instruction
  } br_packet_t;

  /* Speculative Control */
  typedef struct packed {
    spec_mask_t mask;
  } spec_tag_t;
  typedef struct {
    rat_state_t rat_state;
    rob_ptr_t rob_tail;
    lsq_ptr_t lsq_tail;
    spec_mask_t spec_state;
  } spec_snapshot_t;
  typedef enum logic {
    CTRL_CONFIRM,
    CTRL_FLUSH
  } ctrl_type_e;
  typedef struct packed {
    ctrl_type_e ctrl_type;
    spec_mask_t spec_mask;
    core_common_pkg::br_packet_t br_packet;
  } ctrl_data_t;

  function automatic logic ctrl_flush_packet(input ctrl_data_t ctrl, input spec_mask_t instr_mask);
    return ctrl.ctrl_type == CTRL_FLUSH && |(instr_mask & ctrl.spec_mask);
  endfunction

  function automatic spec_mask_t ctrl_apply_mask(input ctrl_data_t ctrl, input spec_mask_t instr_mask);
    return ctrl.ctrl_type == CTRL_CONFIRM ? instr_mask & ~ctrl.spec_mask : instr_mask;
  endfunction

endpackage

`endif
