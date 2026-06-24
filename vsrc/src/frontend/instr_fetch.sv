`ifndef FRONTEND_INSTR_FETCH_SV
`define FRONTEND_INSTR_FETCH_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/frontend/interface.sv"
`endif

module instr_fetch
  import common::addr_t;
  import core_conf_pkg::ISSUE_WIDTH;
  import core_common_pkg::instr_word_t;
  import core_frontend_pkg::fetch_packet_t;
(
    input logic clk, rst,
    pc_if_reg.dst pc_if_reg_dst_i,
    if_id_reg.src if_id_reg_src_o,
    // icache
    icache_bus.req icache_req_io
);


  localparam int ICACHE_INSTR_CNT = core_conf_pkg::ICACHE_LINE_SIZE / 4;
  localparam int ICACHE_INSTR_LOG_CNT = $clog2(ICACHE_INSTR_CNT);

  // recovery state
  logic in_recover_q, in_recover_d;
  // icache recovery request
  addr_t icache_recover_addr_q, icache_recover_addr_d;
  // pipeline register
  logic[ISSUE_WIDTH - 1 : 0] valid_d;
  fetch_packet_t fetch_packet_d[ISSUE_WIDTH];

  // icache driver
  assign icache_req_io.valid = get_icache_valid(
      in_recover_q,
      pc_if_reg_dst_i.valid,
      pc_if_reg_dst_i.mask
  );
  assign icache_req_io.addr = get_icache_addr(
      in_recover_q,
      icache_recover_addr_q,
      pc_if_reg_dst_i.pc_base
  );
  assign icache_req_io.ack = get_icache_ack(
      in_recover_q,
      pc_if_reg_dst_i.valid,
      pc_if_reg_dst_i.mask,
      if_id_reg_src_o.valid,
      if_id_reg_src_o.consume,
      if_id_reg_src_o.flush,
      icache_req_io.done
  );

  // relay flush signal
  assign pc_if_reg_dst_i.flush = if_id_reg_src_o.flush;
  assign pc_if_reg_dst_i.flush_info = if_id_reg_src_o.flush_info;
  assign pc_if_reg_dst_i.consume = get_normal_response_fire(
      in_recover_q,
      pc_if_reg_dst_i.valid,
      pc_if_reg_dst_i.mask,
      if_id_reg_src_o.valid,
      if_id_reg_src_o.consume,
      if_id_reg_src_o.flush,
      icache_req_io.done
  );

  /* Combination Block for the Register Values Next Cycle */
  always_comb begin
    logic output_valid;
    logic normal_response_fire;
    logic recover_response_fire;

    // recovery
    in_recover_d = in_recover_q;
    icache_recover_addr_d = icache_recover_addr_q;
    // pipeline register
    valid_d = if_id_reg_src_o.valid;
    fetch_packet_d = if_id_reg_src_o.fetch_packet;

    output_valid = get_output_valid(if_id_reg_src_o.valid);
    normal_response_fire = get_normal_response_fire(
        in_recover_q,
        pc_if_reg_dst_i.valid,
        pc_if_reg_dst_i.mask,
        if_id_reg_src_o.valid,
        if_id_reg_src_o.consume,
        if_id_reg_src_o.flush,
        icache_req_io.done
    );
    recover_response_fire = get_recover_response_fire(
        in_recover_q,
        icache_req_io.done
    );

    if (output_valid && if_id_reg_src_o.consume) begin
      valid_d = '0;
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        fetch_packet_d[i] = '0;
      end
    end

    if (recover_response_fire) begin
      in_recover_d = 1'b0;
    end

    if (normal_response_fire) begin
      valid_d = pc_if_reg_dst_i.mask;
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        fetch_packet_d[i] = get_fetch_packet(pc_if_reg_dst_i.pc_base,
                                             icache_req_io.instr_word,
                                             pc_if_reg_dst_i.pred_info,
                                             i);
      end
    end

    if (if_id_reg_src_o.flush) begin
      valid_d = '0;
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        fetch_packet_d[i] = '0;
      end

      if (icache_req_io.valid && !icache_req_io.done) begin
        in_recover_d = 1'b1;
        icache_recover_addr_d = icache_req_io.addr;
      end
    end
  end

  /* FF Block to Drive the Register */
  always_ff @(posedge clk) begin
    if (rst) begin
      in_recover_q <= 1'b0;
      icache_recover_addr_q <= '0;
      if_id_reg_src_o.valid <= '0;
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        if_id_reg_src_o.fetch_packet[i] <= '0;
      end
    end else begin
      in_recover_q <= in_recover_d;
      icache_recover_addr_q <= icache_recover_addr_d;
      if_id_reg_src_o.valid <= valid_d;
      if_id_reg_src_o.fetch_packet <= fetch_packet_d;
    end
  end

  /* Function */
  function automatic logic get_icache_valid(
    input logic in_recover,
    input logic pc_valid,
    input logic[ISSUE_WIDTH - 1 : 0] pc_mask
  );
    return in_recover || (pc_valid && |pc_mask);
  endfunction

  function automatic addr_t get_icache_addr(
    input logic in_recover,
    input addr_t recover_addr,
    input addr_t pc_base
  );
    return in_recover ? recover_addr : pc_base;
  endfunction

  function automatic logic get_icache_ack(
    input logic in_recover,
    input logic pc_valid,
    input logic[ISSUE_WIDTH - 1 : 0] pc_mask,
    input logic[ISSUE_WIDTH - 1 : 0] if_id_valid,
    input logic if_id_consume,
    input logic flush,
    input logic icache_done
  );
    return icache_done && (
        get_recover_response_fire(in_recover, icache_done) ||
        get_normal_response_fire(
            in_recover,
            pc_valid,
            pc_mask,
            if_id_valid,
            if_id_consume,
            flush,
            icache_done
        ) ||
        flush
    );
  endfunction

  function automatic logic get_output_valid(
    input logic[ISSUE_WIDTH - 1 : 0] if_id_valid
  );
    return |if_id_valid;
  endfunction

  function automatic logic get_output_ready(
    input logic[ISSUE_WIDTH - 1 : 0] if_id_valid,
    input logic if_id_consume
  );
    return !get_output_valid(if_id_valid) || if_id_consume;
  endfunction

  function automatic logic get_normal_response_fire(
    input logic in_recover,
    input logic pc_valid,
    input logic[ISSUE_WIDTH - 1 : 0] pc_mask,
    input logic[ISSUE_WIDTH - 1 : 0] if_id_valid,
    input logic if_id_consume,
    input logic flush,
    input logic icache_done
  );
    return !in_recover &&
        get_icache_valid(in_recover, pc_valid, pc_mask) &&
        icache_done &&
        get_output_ready(if_id_valid, if_id_consume) &&
        !flush;
  endfunction

  function automatic logic get_recover_response_fire(
    input logic in_recover,
    input logic icache_done
  );
    return in_recover && icache_done;
  endfunction

  function automatic fetch_packet_t get_fetch_packet(
    input addr_t pc_base,
    input instr_word_t instr_word[ICACHE_INSTR_CNT],
    input core_common_pkg::pred_info_t pred_info[ISSUE_WIDTH],
    input int idx
  );
    fetch_packet_t fetch_packet;
    int unsigned instr_idx;
    instr_idx = int'(get_icache_idx(pc_base)) + idx;
    fetch_packet = '{
      instr_word: instr_word[instr_idx],
      pc:         pc_base + addr_t'(idx) * addr_t'(4),
      pred_info:  pred_info[idx]
    };
    return fetch_packet;
  endfunction

  function automatic logic[ICACHE_INSTR_LOG_CNT - 1 : 0] get_icache_idx(
    input addr_t pc
  );
    return pc[ICACHE_INSTR_LOG_CNT + 1 : 2];
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::file_log(
        "instr_fetch",
        $sformatf(
          "pc_valid=%0b pc_base=%016h pc_mask=%b ic_valid=%0b ic_done=%0b if_valid=%b if_consume=%0b recover=%0b recover_addr=%016h flush=%0b\n",
          pc_if_reg_dst_i.valid,
          pc_if_reg_dst_i.pc_base,
          pc_if_reg_dst_i.mask,
          icache_req_io.valid,
          icache_req_io.done,
          valid_d,
          if_id_reg_src_o.consume,
          in_recover_d,
          icache_recover_addr_d,
          if_id_reg_src_o.flush
        )
      );
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "pc_cnt=%0d if_cnt=%0d recover=%0b icache_req=%0b icache_done=%0b flush=%0b\n",
          pc_if_reg_dst_i.valid ? $countones(pc_if_reg_dst_i.mask) : 0,
          $countones(if_id_reg_src_o.valid),
          in_recover_q,
          icache_req_io.valid,
          icache_req_io.done,
          if_id_reg_src_o.flush
        )
      );
    end
  end

endmodule

`endif
