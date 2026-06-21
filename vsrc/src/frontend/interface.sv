`ifndef FRONTEND_INTERFACE_SV
`define FRONTEND_INTERFACE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"

/**
 * Interface for requesting a branch prediction.
 *
 * next_pc indicate the start of the next sequence of pcs.
 * tail_idx indicate the ending index of the next pcs:
 * So if tail_idx = 0, then there only 1 pc is predicted (next_pc);
 * if tail_idx = 2, then 3 pcs are predicted (next_pc, next_pc + 4,
 * next_pc + 8).
 * 
 * Requests must be resolved combinationally.
 */
interface br_pred;
  common::addr_t curr_pc;
  logic tail_pc_br;
  common::addr_t tail_pc_br_target;
  common::addr_t next_pc;
  logic[core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0] tail_idx;

  modport req(
    output curr_pc,
    input next_pc,
    input tail_pc_br,
    input tail_pc_br_target,
    input tail_idx
  );

  modport resp(
    input curr_pc,
    output next_pc,
    output tail_pc_br,
    output tail_pc_br_target,
    output tail_idx
  );
endinterface // br_pred

/**
 * Interface for the pc-instruction_fetch pipeline register.
 *
 * The valid-consume interface follows the general requirements in
 * docs/report.typ
 * pc_base: The base pc for a batch of pcs, batch size matches ISSUE_WIDTH.
 * mask: Masking for which pcs are actually activated.
 * Within one batch, lower indices correspond to older/lower-address
 * instructions and must preserve program order.
 * flush: 1-bit flush signal
 * flush_info: Contains the pc to redirect to during the flush.
 *
 * The flush signal will be sent from the dst modport.
 */
interface pc_if_reg;
  logic                                     valid;
  common::addr_t                            pc_base;
  logic[core_conf_pkg::ISSUE_WIDTH - 1 : 0] mask;
  core_common_pkg::pred_info_t              pred_info[core_conf_pkg::ISSUE_WIDTH];
  logic                                     consume;
  logic                                     flush;
  core_common_pkg::flush_info_t             flush_info;
  
  modport src(
    output  valid,
    output  pc_base,
    output  mask,
    output  pred_info,
    input   consume,
    input   flush,
    input   flush_info
  );

  modport dst(
    input   valid,
    input   pc_base,
    input   mask,
    input   pred_info,
    output  consume,
    output  flush,
    output  flush_info
  );
endinterface // pc_if_reg

/**
 * Interface for the icache.
 *
 * Every request returns all instructions in one cache line.
 * So the bottom bits (based on how long a cache line is) of the request address
 * will be ignore.
 */
interface icache_bus;
  localparam INSTR_CNT = core_conf_pkg::ICACHE_LINE_SIZE / 4;

  logic valid, done, ack;
  common::addr_t addr;
  core_common_pkg::instr_word_t instr_word[INSTR_CNT];

  modport req(
    output valid,
    output addr,
    output ack,
    input done,
    input instr_word
  );

  modport resp(
    input valid,
    input addr,
    input ack,
    output done,
    output instr_word
  );
endinterface // icache

/**
 * Instruction_fetch-instruction_decode pipeline register.
 *
 * Within one batch, lower indices correspond to older/lower-address
 * instructions and must preserve program order.
 * flush & flush_info should be relayed up the pipeline to the pc.
 */
interface if_id_reg;
  core_frontend_pkg::fetch_packet_t fetch_packet[core_conf_pkg::ISSUE_WIDTH];
  logic[core_conf_pkg::ISSUE_WIDTH - 1 : 0] valid;
  logic                                     consume;
  logic                                     flush;
  core_common_pkg::flush_info_t             flush_info;
  
  modport src(
    output  fetch_packet,
    output  valid,
    input   consume,
    input   flush,
    input   flush_info
  );

  modport dst(
    input  fetch_packet,
    input  valid,
    output consume,
    output flush,
    output flush_info
  );
endinterface // pc_if_reg

/**
 * instruction_decode-fusion_buffer pipeline register.
 *
 * Within one batch, lower indices correspond to older/lower-address
 * instructions and must preserve program order.
 * flush & flush_info should be relayed up the pipeline to the pc.
 */
interface id_fusion_reg;
  core_frontend_pkg::decode_packet_t decode_packet[core_conf_pkg::ISSUE_WIDTH];
  logic[core_conf_pkg::ISSUE_WIDTH - 1 : 0] valid;
  logic[core_conf_pkg::ISSUE_LOG_WIDTH : 0] consume_cnt;
  logic flush;
  core_common_pkg::flush_info_t flush_info;

  modport src(
    output decode_packet,
    output valid,
    input consume_cnt,
    input flush,
    input flush_info
  );

  modport dst(
    input decode_packet,
    input valid,
    output consume_cnt,
    output flush,
    output flush_info
  );
endinterface // id_fusion_reg

`endif
