`ifndef BACKEND_INTERFACE_SV
`define BACKEND_INTERFACE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`endif

// Pipeline modules: dispatch; register read; issue queue; functional units;
// completion buffer; write back

/*
 * Handshake convention:
 * - Ordered instruction batches use valid_cnt and consume_cnt. The valid
 *   packets are lanes [0:valid_cnt-1], and consume_cnt consumes a prefix of
 *   that compact list.
 * - valid/consume masks are for scalar packets or explicitly documented
 *   independent resource lanes. Ordered instruction-batch masks must not use
 *   consume_cnt.
 */

/* Pipeline-to-Pipeline Interfaces */

/**
 * dispatch-register_read pipeline register.
 *
 * Within one batch, lower indices correspond to older instructions and must
 * preserve program order.
 * ctrl & ctrl_data should be relayed through the backend pipeline.
 */
interface dispatch_rr_reg;
  core_common_pkg::issue_size_t valid_cnt;
  core_backend_pkg::issue_packet_t issue_packet[core_conf_pkg::ISSUE_WIDTH];
  core_common_pkg::issue_size_t consume_cnt;
  logic ctrl;
  core_backend_pkg::ctrl_data_t ctrl_data;

  modport src(
    output valid_cnt,
    output issue_packet,
    input consume_cnt,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid_cnt,
    input issue_packet,
    output consume_cnt,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    if (!$isunknown({consume_cnt, valid_cnt, ctrl})) begin
      assert (consume_cnt <= valid_cnt || ctrl)
        else $error("dispatch_rr_reg consumed more packets than valid_cnt");
    end
  end
`endif
endinterface // dispatch_rr_reg

/**
 * register_read-issue_queue pipeline register.
 *
 * Within one batch, lower indices correspond to older instructions and must
 * preserve program order.
 * ctrl & ctrl_data should be relayed through the backend pipeline.
 */
interface rr_iq_reg;
  core_common_pkg::issue_size_t valid_cnt;
  core_backend_pkg::rr_iq_packet_t packet[core_conf_pkg::ISSUE_WIDTH];
  core_common_pkg::issue_size_t consume_cnt;
  logic ctrl;
  core_backend_pkg::ctrl_data_t ctrl_data;

  modport src(
    output valid_cnt,
    output packet,
    input consume_cnt,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid_cnt,
    input packet,
    output consume_cnt,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    if (!$isunknown({consume_cnt, valid_cnt, ctrl})) begin
      assert (consume_cnt <= valid_cnt || ctrl)
        else $error("rr_iq_reg consumed more packets than valid_cnt");
    end
  end
`endif
endinterface // rr_iq_reg

/**
 * issue_queue-lsu pipeline register.
 *
 * Load/store instructions bypass register_read and are sent directly to the
 * LSU. This register is one-wide because it feeds one selected LSU lane.
 * valid and consume are independent LSU-lane masks, not ordered instruction
 * batch masks.
 * ctrl & ctrl_data should be relayed through the backend pipeline.
 */
interface iq_lsu_reg;
  logic valid[core_conf_pkg::LSU_CNT];
  logic consume[core_conf_pkg::LSU_CNT];
  logic ctrl[core_conf_pkg::LSU_CNT];
  core_backend_pkg::ctrl_data_t ctrl_data[core_conf_pkg::LSU_CNT];
  core_backend_pkg::lsu_exec_packet_t exec_packet[core_conf_pkg::LSU_CNT];

  modport src(
    output valid,
    output exec_packet,
    input consume,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid,
    input exec_packet,
    output consume,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    for (int i = 0; i < core_conf_pkg::LSU_CNT; i++) begin
      if (!$isunknown({consume[i], valid[i], ctrl[i]})) begin
        assert (!consume[i] || valid[i] || ctrl[i])
          else $error("iq_lsu_reg consumed an invalid lane");
      end
    end
  end
`endif
endinterface // iq_lsu_reg

/**
 * issue_queue-addr_gen pipeline register.
 *
 * valid and consume are independent address-generator lanes, not ordered
 * instruction batch masks.
 */
interface iq_addr_gen_reg;
  logic valid[core_conf_pkg::LSU_CNT];
  logic consume[core_conf_pkg::LSU_CNT];
  logic ctrl[core_conf_pkg::LSU_CNT];
  core_backend_pkg::ctrl_data_t ctrl_data[core_conf_pkg::LSU_CNT];
  core_backend_pkg::addr_gen_exec_packet_t exec_packet[core_conf_pkg::LSU_CNT];

  modport src(
    output valid,
    output exec_packet,
    input consume,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid,
    input exec_packet,
    output consume,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    for (int i = 0; i < core_conf_pkg::LSU_CNT; i++) begin
      if (!$isunknown({consume[i], valid[i], ctrl[i]})) begin
        assert (!consume[i] || valid[i] || ctrl[i])
          else $error("iq_addr_gen_reg consumed an invalid lane");
      end
    end
  end
`endif
endinterface // iq_addr_gen_reg

/**
 * load_store_queue-lsu pipeline register.
 *
 * valid and consume are independent LSU-lane masks, not ordered instruction
 * batch masks.
 */
interface lsq_lsu_reg;
  logic valid[core_conf_pkg::LSU_CNT];
  logic consume[core_conf_pkg::LSU_CNT];
  logic ctrl[core_conf_pkg::LSU_CNT];
  core_backend_pkg::ctrl_data_t ctrl_data[core_conf_pkg::LSU_CNT];
  core_backend_pkg::lsu_exec_packet_t exec_packet[core_conf_pkg::LSU_CNT];

  modport src(
    output valid,
    output exec_packet,
    input consume,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid,
    input exec_packet,
    output consume,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    for (int i = 0; i < core_conf_pkg::LSU_CNT; i++) begin
      if (!$isunknown({consume[i], valid[i], ctrl[i]})) begin
        assert (!consume[i] || valid[i] || ctrl[i])
          else $error("lsq_lsu_reg consumed an invalid lane");
      end
    end
  end
`endif
endinterface // lsq_lsu_reg

/**
 * issue_queue-alu pipeline register.
 *
 * valid and consume are independent ALU-lane masks, not ordered instruction
 * batch masks.
 */
interface iq_alu_reg;
  logic valid[core_conf_pkg::ALU_CNT];
  logic consume[core_conf_pkg::ALU_CNT];
  logic ctrl[core_conf_pkg::ALU_CNT];
  core_backend_pkg::ctrl_data_t ctrl_data[core_conf_pkg::ALU_CNT];
  core_backend_pkg::alu_exec_packet_t exec_packet[core_conf_pkg::ALU_CNT];

  modport src(
    output valid,
    output exec_packet,
    input consume,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid,
    input exec_packet,
    output consume,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    for (int i = 0; i < core_conf_pkg::ALU_CNT; i++) begin
      if (!$isunknown({consume[i], valid[i], ctrl[i]})) begin
        assert (!consume[i] || valid[i] || ctrl[i])
          else $error("iq_alu_reg consumed an invalid lane");
      end
    end
  end
`endif
endinterface // iq_alu_reg

/**
 * issue_queue-mul pipeline register.
 *
 * valid and consume are independent MUL-lane masks, not ordered instruction
 * batch masks.
 */
interface iq_mul_reg;
  logic valid[core_conf_pkg::MUL_CNT];
  logic consume[core_conf_pkg::MUL_CNT];
  logic ctrl[core_conf_pkg::MUL_CNT];
  core_backend_pkg::ctrl_data_t ctrl_data[core_conf_pkg::MUL_CNT];
  core_backend_pkg::mul_exec_packet_t exec_packet[core_conf_pkg::MUL_CNT];

  modport src(
    output valid,
    output exec_packet,
    input consume,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid,
    input exec_packet,
    output consume,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    for (int i = 0; i < core_conf_pkg::MUL_CNT; i++) begin
      if (!$isunknown({consume[i], valid[i], ctrl[i]})) begin
        assert (!consume[i] || valid[i] || ctrl[i])
          else $error("iq_mul_reg consumed an invalid lane");
      end
    end
  end
`endif
endinterface // iq_mul_reg

/**
 * issue_queue-div pipeline register.
 *
 * valid and consume are independent DIV-lane masks, not ordered instruction
 * batch masks.
 */
interface iq_div_reg;
  logic valid[core_conf_pkg::DIV_CNT];
  logic consume[core_conf_pkg::DIV_CNT];
  logic ctrl[core_conf_pkg::DIV_CNT];
  core_backend_pkg::ctrl_data_t ctrl_data[core_conf_pkg::DIV_CNT];
  core_backend_pkg::div_exec_packet_t exec_packet[core_conf_pkg::DIV_CNT];

  modport src(
    output valid,
    output exec_packet,
    input consume,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid,
    input exec_packet,
    output consume,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    for (int i = 0; i < core_conf_pkg::DIV_CNT; i++) begin
      if (!$isunknown({consume[i], valid[i], ctrl[i]})) begin
        assert (!consume[i] || valid[i] || ctrl[i])
          else $error("iq_div_reg consumed an invalid lane");
      end
    end
  end
`endif
endinterface // iq_div_reg

/**
 * issue_queue-bru pipeline register.
 *
 * valid and consume are independent BRU-lane masks, not ordered instruction
 * batch masks.
 */
interface iq_bru_reg;
  logic valid[core_conf_pkg::BRU_CNT];
  logic consume[core_conf_pkg::BRU_CNT];
  logic ctrl[core_conf_pkg::BRU_CNT];
  core_backend_pkg::ctrl_data_t ctrl_data[core_conf_pkg::BRU_CNT];
  core_backend_pkg::bru_exec_packet_t exec_packet[core_conf_pkg::BRU_CNT];

  modport src(
    output valid,
    output exec_packet,
    input consume,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid,
    input exec_packet,
    output consume,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    for (int i = 0; i < core_conf_pkg::BRU_CNT; i++) begin
      if (!$isunknown({consume[i], valid[i], ctrl[i]})) begin
        assert (!consume[i] || valid[i] || ctrl[i])
          else $error("iq_bru_reg consumed an invalid lane");
      end
    end
  end
`endif
endinterface // iq_bru_reg

/**
 * functional_unit-completion_buffer pipeline register.
 *
 * valid and consume are independent completion-source masks, not ordered
 * instruction batch masks.
 */
interface fu_completion_reg;
  logic valid[core_conf_pkg::COMPLETION_BUFFER_SIZE];
  logic consume[core_conf_pkg::COMPLETION_BUFFER_SIZE];
  logic ctrl[core_conf_pkg::COMPLETION_BUFFER_SIZE];
  core_backend_pkg::ctrl_data_t ctrl_data[core_conf_pkg::COMPLETION_BUFFER_SIZE];
  core_backend_pkg::completion_packet_t completion_packet[core_conf_pkg::COMPLETION_BUFFER_SIZE];

  modport src(
    output valid,
    output completion_packet,
    input consume,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid,
    input completion_packet,
    output consume,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    for (int i = 0; i < core_conf_pkg::COMPLETION_BUFFER_SIZE; i++) begin
      if (!$isunknown({consume[i], valid[i], ctrl[i]})) begin
        assert (!consume[i] || valid[i] || ctrl[i])
          else $error("fu_completion_reg consumed an invalid lane");
      end
    end
  end
`endif
endinterface // fu_completion_reg

/**
 * completion_buffer-write_back pipeline register.
 */
interface completion_wb_reg;
  logic valid;
  logic consume;
  logic ctrl;
  core_backend_pkg::ctrl_data_t ctrl_data;
  core_backend_pkg::completion_packet_t completion_packet;

  modport src(
    output valid,
    output completion_packet,
    input consume,
    input ctrl,
    input ctrl_data
  );

  modport dst(
    input valid,
    input completion_packet,
    output consume,
    output ctrl,
    output ctrl_data
  );

`ifndef SYNTHESIS
  always_comb begin
    if (!$isunknown({consume, valid, ctrl})) begin
      assert (!consume || valid || ctrl)
        else $error("completion_wb_reg consumed an invalid packet");
    end
  end
`endif
endinterface // completion_wb_reg

/* Pipeline-to-Other Interfaces */

/**
 * Speculative state step.
 *
 * Output must be resolved combinationally.
 */
interface spec_step;
  logic valid;
  logic full;
  core_backend_pkg::spec_mask_t spec_mask;

  modport req(
    output valid,
    input full,
    input spec_mask
  );

  modport resp(
    input valid,
    output full,
    output spec_mask
  );
endinterface // spec_step

/**
 * One-way valid-done channel for branch-resolution packets.
 */
interface br_exec;
  logic valid[core_conf_pkg::BRU_CNT];
  logic done[core_conf_pkg::BRU_CNT];
  core_backend_pkg::br_packet_t br_packet[core_conf_pkg::BRU_CNT];

  modport req(
    output valid,
    output br_packet,
    input done
  );

  modport resp(
    input valid,
    input br_packet,
    output done
  );
endinterface // br_packet_reg

/**
 * Register alias table dispatch interface.
 *
 * Physical register path must be resolved combinationally, but the actual
 * hardware change to rat state happens in 1 cycle.
 * free_cnt is capped to ISSUE_WIDTH and lets dispatch enforce allocation
 * capacity while it walks the compact ordered batch.
 */
interface rat_dispatch;
  core_common_pkg::issue_size_t valid_cnt;
  core_common_pkg::creg_path_t creg_path[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::preg_path_t preg_path[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::preg_dst_t stale_reg[core_conf_pkg::ISSUE_WIDTH];
  core_common_pkg::issue_size_t free_cnt;

  modport req(
    output valid_cnt,
    output creg_path,
    input free_cnt,
    input preg_path,
    input stale_reg
  );

  modport resp(
    input valid_cnt,
    input creg_path,
    output free_cnt,
    output preg_path,
    output stale_reg
  );
endinterface // rat_dispatch

/**
 * Request/response channel for ROB dispatch.
 *
 * valid is a lane mask. It is not a count interface because the ROB receives
 * exactly the lanes marked valid in the request.
 * Response is resolved combinationally but hardware change takes 1 cycle.
 */
interface rob_dispatch;
  logic[core_conf_pkg::ISSUE_WIDTH - 1 : 0] valid;
  core_common_pkg::instr_packet_t instr_packet[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::preg_dst_t preg_dst[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::preg_dst_t stale_preg_dst[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::spec_mask_t instr_mask[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::rob_size_t free_cnt;
  core_backend_pkg::rob_idx_t next_idx;

  modport req(
    output valid,
    output instr_packet,
    output preg_dst,
    output stale_preg_dst,
    output instr_mask,
    input free_cnt,
    input next_idx
  );

  modport resp(
    input valid,
    input instr_packet,
    input preg_dst,
    input stale_preg_dst,
    input instr_mask,
    output free_cnt,
    output next_idx
  );
endinterface // rob_dispatch

/**
 * Request/response channel for LSQ dispatch.
 *
 * valid is a lane mask so non-load/store instructions can be skipped in place.
 * valid port must only enable load/store instructions. Having non-load/store
 * instructions in the instr_packet field is fine as long as valid = 0.
 * Dispatch takes 1 cycle.
 */
interface lsq_dispatch;
  logic[core_conf_pkg::ISSUE_WIDTH - 1 : 0] valid;
  core_common_pkg::instr_packet_t instr_packet[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::lsq_size_t free_cnt;
  core_backend_pkg::lsq_idx_t next_idx;

  modport req(
    output valid,
    output instr_packet,
    input free_cnt,
    input next_idx
  );

  modport resp(
    input valid,
    input instr_packet,
    output free_cnt,
    output next_idx
  );
endinterface // lsq_dispatch

/**
 * Request/response channel for physical-register reads.
 *
 * Response is resolved combinationally.
 */
interface prf_read;
  core_backend_pkg::preg_addr_t rs1[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::preg_addr_t rs2[core_conf_pkg::ISSUE_WIDTH];
  common::word_t data1[core_conf_pkg::ISSUE_WIDTH];
  common::word_t data2[core_conf_pkg::ISSUE_WIDTH];
  logic ready1[core_conf_pkg::ISSUE_WIDTH];
  logic ready2[core_conf_pkg::ISSUE_WIDTH];

  modport req(
    output rs1,
    output rs2,
    input data1,
    input data2,
    input ready1,
    input ready2
  );

  modport resp(
    input rs1,
    input rs2,
    output data1,
    output data2,
    output ready1,
    output ready2
  );
endinterface // prf_read

/**
 * Request/response channel for address-generator physical-register reads.
 *
 * Response is resolved combinationally.
 */
interface prf_addr_read;
  core_backend_pkg::preg_addr_t rs1, rs2;
  common::word_t data1, data2;

  modport req(
    output rs1,
    output rs2,
    input data1,
    input data2
  );

  modport resp(
    input rs1,
    input rs2,
    output data1,
    output data2
  );
endinterface // prf_addr_read

/**
 * One-way channel for reserving a physical register destination.
 *
 * Allocation marks rd invalid until writeback produces the value.
 */
interface prf_alloc;
  core_common_pkg::issue_size_t valid_cnt;
  core_backend_pkg::preg_addr_t rd[core_conf_pkg::ISSUE_WIDTH];

  modport emit(
    output valid_cnt,
    output rd
  );

  modport receive(
    input valid_cnt,
    input rd
  );
endinterface // prf_alloc

/**
 * One-way channel for freeing a physical register.
 *
 * Freeing marks addr invalid because it no longer holds a live value.
 */
interface prf_free;
  core_common_pkg::issue_size_t valid_cnt;
  core_backend_pkg::preg_addr_t addr[core_conf_pkg::ISSUE_WIDTH];

  modport emit(
    output valid_cnt,
    output addr
  );

  modport receive(
    input valid_cnt,
    input addr
  );
endinterface // prf_free

/**
 * One-way valid-mask channel for physical-register writeback requests.
 *
 * Register file write must take exactly 1 cycle.
 */
interface prf_write;
  logic valid[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::preg_addr_t rd[core_conf_pkg::ISSUE_WIDTH];
  common::word_t data[core_conf_pkg::ISSUE_WIDTH];

  modport emit(
    output valid,
    output rd,
    output data
  );

  modport receive(
    input valid,
    input rd,
    input data
  );
endinterface // preg_write

/**
 * One-way valid-mask channel for retiring bypass entries after writeback.
 */
interface bypass_free;
  logic valid[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::preg_addr_t rd[core_conf_pkg::ISSUE_WIDTH];

  modport emit(
    output valid,
    output rd
  );

  modport receive(
    input valid,
    input rd
  );
endinterface // bypass_free

/**
 * One-way valid-mask channel for architectural-register writeback requests.
 *
 * Register file write must take exactly 1 cycle.
 */
interface crf_write;
  logic valid[core_conf_pkg::ISSUE_WIDTH];
  common::creg_addr_t rd[core_conf_pkg::ISSUE_WIDTH];
  common::word_t data[core_conf_pkg::ISSUE_WIDTH];

  modport emit(
    output valid,
    output rd,
    output data
  );

  modport receive(
    input valid,
    input rd,
    input data
  );
endinterface // creg_write

/**
 * One-way valid channel for LSQ address/data update requests.
 *
 * Update must take exactly 1 cycle.
 */
interface lsq_addr_update;
  logic valid;
  logic data_valid;
  core_backend_pkg::lsq_idx_t entry_idx;
  common::addr_t addr;
  common::word_t data;
  core_backend_pkg::preg_dst_t dst_reg;
  core_common_pkg::ls_instr_t instr;
  core_backend_pkg::rob_idx_t rob_idx;
  core_backend_pkg::spec_mask_t instr_mask;

  modport emit(
    output valid,
    output data_valid,
    output entry_idx,
    output addr,
    output data,
    output dst_reg,
    output instr,
    output rob_idx,
    output instr_mask
  );

  modport receive(
    input valid,
    input data_valid,
    input entry_idx,
    input addr,
    input data,
    input dst_reg,
    input instr,
    input rob_idx,
    input instr_mask
  );
endinterface // lsq_addr_update

/**
 * One-way valid-mask channel for LSQ data update requests.
 *
 * Update must take exactly 1 cycle.
 */
interface lsq_data_update;
  logic valid[core_conf_pkg::LSU_CNT];
  core_backend_pkg::lsq_idx_t entry_idx[core_conf_pkg::LSU_CNT];
  common::word_t data[core_conf_pkg::LSU_CNT];

  modport emit(
    output valid,
    output entry_idx,
    output data
  );

  modport receive(
    input valid,
    input entry_idx,
    input data
  );
endinterface // lsq_data_update

/**
 * Request/response channel for reading and retiring the LSQ head.
 *
 * Retiring takes 1 cycle.
 */
interface lsq_cmt;
  core_common_pkg::issue_size_t valid_cnt;
  core_common_pkg::issue_size_t cmt_cnt;
  core_backend_pkg::lsq_entry_t entries[core_conf_pkg::ISSUE_WIDTH];

  modport req(
    input valid_cnt,
    input entries,
    output cmt_cnt
  );

  modport resp(
    output valid_cnt,
    output entries,
    input cmt_cnt
  );
endinterface // lsq_cmt

/**
 * Request/response channel for LSQ store-to-load forwarding queries.
 *
 * Response must be resolved combinationally.
 */
interface lsq_fwd;
  common::addr_t addr[core_conf_pkg::LSU_CNT];
  common::msize_t size[core_conf_pkg::LSU_CNT];
  core_backend_pkg::lsq_idx_t idx[core_conf_pkg::LSU_CNT];
  logic valid[core_conf_pkg::LSU_CNT];
  common::word_t data[core_conf_pkg::LSU_CNT];

  modport req(
    output addr,
    output size,
    output idx,
    input valid,
    input data
  );

  modport resp(
    input addr,
    input size,
    input idx,
    output valid,
    output data
  );
endinterface // lsq_fwd

/**
 * Read interface for the data cache.
 *
 * addr will be truncated to match the cache line.
 */
interface dcache_rbus;
  logic valid[core_conf_pkg::LSU_CNT];
  logic accept[core_conf_pkg::LSU_CNT];
  logic done[core_conf_pkg::LSU_CNT];
  logic ack[core_conf_pkg::LSU_CNT];
  common::addr_t addr[core_conf_pkg::LSU_CNT];
  logic[core_conf_pkg::DCACHE_LINE_SIZE * 8 - 1 : 0] data[core_conf_pkg::LSU_CNT];

  modport req(
    output valid,
    output addr,
    output ack,
    input accept,
    input done,
    input data
  );

  modport resp(
    input valid,
    input addr,
    input ack,
    output accept,
    output done,
    output data
  );
endinterface // dcache_bus

/**
 * Write interface for the data cache.
 *
 * addr will be truncated to match the cache line.
 */
interface dcache_wbus;
  logic valid[core_conf_pkg::ISSUE_WIDTH];
  logic done[core_conf_pkg::ISSUE_WIDTH];
  logic ack[core_conf_pkg::ISSUE_WIDTH];
  common::addr_t addr[core_conf_pkg::ISSUE_WIDTH];
  logic[core_conf_pkg::DCACHE_LINE_SIZE - 1 : 0] strobe[core_conf_pkg::ISSUE_WIDTH];
  logic[core_conf_pkg::DCACHE_LINE_SIZE * 8 - 1 : 0] data[core_conf_pkg::ISSUE_WIDTH];

  modport req(
    output valid,
    output addr,
    output strobe,
    output data,
    input done,
    output ack
  );

  modport resp(
    input valid,
    input addr,
    input strobe,
    input data,
    output done,
    input ack
  );
endinterface // dcache_bus

interface rob_complete;
  core_common_pkg::issue_size_t valid_cnt;
  core_backend_pkg::rob_idx_t rob_indices[core_conf_pkg::ISSUE_WIDTH];
  core_backend_pkg::pdata_dst_t dst_data[core_conf_pkg::ISSUE_WIDTH];

  modport emit(output valid_cnt, output rob_indices, output dst_data);
  modport receive(input valid_cnt, input rob_indices, input dst_data);
endinterface // rob_complete

interface pipeline_ctrl;
  logic valid;
  core_backend_pkg::ctrl_data_t ctrl;

  modport emit(output valid, output ctrl);
  modport receive(input valid, input ctrl);
endinterface // pipeline_ctrl

/* Other Interfaces */

/**
 * Interface for freeing rat allocation.
 *
 * addr[0:valid_cnt-1] is a compact list in commit order.
 * Freeing must be done in 1 cycle.
 */
interface rat_free;
  core_common_pkg::issue_size_t valid_cnt;
  core_backend_pkg::preg_addr_t addr[core_conf_pkg::ISSUE_WIDTH];

  modport emit(
    output valid_cnt,
    output addr
  );

  modport receive(
    input valid_cnt,
    input addr
  );
endinterface // rat_free

/**
 * One-way valid-consume channel for RAT recovery snapshots.
 *
 * Recover must take exactly 1 cycle.
 */
interface rat_recover;
  logic valid;
  core_backend_pkg::rat_state_t rat_state;

  modport emit(
    output valid,
    output rat_state
  );

  modport receive(
    input valid,
    input rat_state
  );
endinterface // rat_recover

/**
 * One-way valid-consume channel for ROB recovery pointers.
 *
 * Recover must take exactly 1 cycle.
 */
interface rob_recover;
  logic valid;
  core_backend_pkg::rob_ptr_t rob_tail;

  modport emit(
    output valid,
    output rob_tail
  );

  modport receive(
    input valid,
    input rob_tail
  );
endinterface // rob_recover

/**
 * One-way valid-consume channel for LSQ recovery pointers.
 *
 * Recover must take exactly 1 cycle.
 */
interface lsq_recover;
  logic valid;
  core_backend_pkg::lsq_ptr_t lsq_tail;

  modport emit(
    output valid,
    output lsq_tail
  );

  modport receive(
    input valid,
    input lsq_tail
  );
endinterface // lsq_recover

interface rob_cmt;
  core_common_pkg::issue_size_t valid_cnt;
  core_common_pkg::issue_size_t cmt_cnt;
  core_backend_pkg::rob_entry_t entries[core_conf_pkg::ISSUE_WIDTH];

  modport req(
    input valid_cnt,
    input entries,
    output cmt_cnt
  );

  modport resp(
    output valid_cnt,
    output entries,
    input cmt_cnt
  );
endinterface // rob_cmt


`endif
