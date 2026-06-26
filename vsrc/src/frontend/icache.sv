`ifndef FRONTEND_ICACHE_SV
`define FRONTEND_ICACHE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/interface.sv"
`include "src/frontend/interface.sv"
`endif

/*
 * icache
 *
 * Read-only instruction cache accessed by instr_fetch through bi_com and backed
 * by mem_adapter's shared memory request path.
 *
 * Timing contract:
 * - Cache hits may complete in the request cycle through done.
 * - Misses accept one request, hold internal busy state, and later assert done
 *   with the fetched instruction word.
 * - The cache does not understand pipeline flushes. The requester must ignore or
 *   drain stale accepted requests during frontend recovery.
 * - req_data must remain stable until accept; resp_data is valid only with done.
 */
module icache
  import common::addr_t;
  import common::word_t;
  import core_conf_pkg::ICACHE_ASSOC_LOG_SIZE;
  import core_conf_pkg::ICACHE_ASSOC_SIZE;
  import core_conf_pkg::ICACHE_SET_LOG_CNT;
  import core_conf_pkg::ICACHE_SET_CNT;
  import core_conf_pkg::ICACHE_LINE_SIZE;
  import core_common_pkg::instr_word_t;
(
    input logic clk, rst,
    icache_bus.resp resp_io,
    ibus.req bus_req_io
);

  localparam int LINE_BYTE_LOG_CNT = $clog2(ICACHE_LINE_SIZE);
  localparam int INSTR_CNT = ICACHE_LINE_SIZE / 4;

  typedef enum logic {
    IcacheIdle,
    IcacheMiss
  } state_e;
  typedef logic[ICACHE_SET_LOG_CNT - 1 : 0] set_idx_t;
  typedef logic[ICACHE_ASSOC_LOG_SIZE - 1 : 0] way_idx_t;
  typedef logic[common::XLEN - ICACHE_SET_LOG_CNT - LINE_BYTE_LOG_CNT - 1 : 0] tag_t;
  typedef instr_word_t instr_word_batch_t[INSTR_CNT];

  state_e state_d, state_q;
  addr_t miss_addr_d, miss_addr_q;
  logic response_valid_d, response_valid_q;
  instr_word_batch_t response_instr_word_d, response_instr_word_q;

  logic valid_q[ICACHE_SET_CNT][ICACHE_ASSOC_SIZE];
  tag_t tag_q[ICACHE_SET_CNT][ICACHE_ASSOC_SIZE];
  word_t data_q[ICACHE_SET_CNT][ICACHE_ASSOC_SIZE];
  way_idx_t replace_way_q[ICACHE_SET_CNT];

`ifndef SYNTHESIS
  longint unsigned perf_req_cnt;
  longint unsigned perf_hit_cnt;
  longint unsigned perf_miss_cnt;
  longint unsigned perf_miss_cycle_cnt;
  longint unsigned perf_resp_cnt;
`endif

  assign resp_io.done = response_valid_q;
  assign resp_io.instr_word = response_instr_word_q;

  assign bus_req_io.valid = state_q == IcacheMiss;
  assign bus_req_io.addr = align_line_addr(miss_addr_q);
  assign bus_req_io.ack = bus_req_io.done;

  /* Combination Block for the Register Values Next Cycle */
  always_comb begin
    logic hit;
    word_t hit_line;

    state_d = state_q;
    miss_addr_d = miss_addr_q;
    response_valid_d = response_valid_q;
    response_instr_word_d = response_instr_word_q;

    hit = get_hit(resp_io.addr, valid_q, tag_q);
    hit_line = get_hit_line(resp_io.addr, valid_q, tag_q, data_q);

    if (response_valid_q && resp_io.ack) begin
      response_valid_d = 1'b0;
      for (int i = 0; i < INSTR_CNT; i++) begin
        response_instr_word_d[i] = '0;
      end
    end

    unique case (state_q)
      IcacheIdle: begin
        if (!response_valid_q && resp_io.valid) begin
          if (hit) begin
            response_valid_d = 1'b1;
            response_instr_word_d = line_to_instr_word(hit_line);
          end else begin
            state_d = IcacheMiss;
            miss_addr_d = resp_io.addr;
          end
        end
      end

      IcacheMiss: begin
        if (bus_req_io.done) begin
          state_d = IcacheIdle;
          response_valid_d = 1'b1;
          response_instr_word_d = line_to_instr_word(bus_req_io.data);
        end
      end

      default: begin
        state_d = IcacheIdle;
        miss_addr_d = '0;
        response_valid_d = 1'b0;
        for (int i = 0; i < INSTR_CNT; i++) begin
          response_instr_word_d[i] = '0;
        end
      end
    endcase
  end

  /* FF Block to Drive the Register */
  always_ff @(posedge clk) begin
    if (rst) begin
      state_q <= IcacheIdle;
      miss_addr_q <= '0;
      response_valid_q <= 1'b0;
      for (int i = 0; i < INSTR_CNT; i++) begin
        response_instr_word_q[i] <= '0;
      end
      for (int set = 0; set < ICACHE_SET_CNT; set++) begin
        replace_way_q[set] <= '0;
        for (int way = 0; way < ICACHE_ASSOC_SIZE; way++) begin
          valid_q[set][way] <= 1'b0;
          tag_q[set][way] <= '0;
          data_q[set][way] <= '0;
        end
      end
    end else begin
      state_q <= state_d;
      miss_addr_q <= miss_addr_d;
      response_valid_q <= response_valid_d;
      for (int i = 0; i < INSTR_CNT; i++) begin
        response_instr_word_q[i] <= response_instr_word_d[i];
      end

      if (state_q == IcacheMiss && bus_req_io.done) begin
        set_idx_t fill_set;
        way_idx_t fill_way;

        fill_set = get_set_idx(miss_addr_q);
        fill_way = replace_way_q[fill_set];

        valid_q[fill_set][fill_way] <= 1'b1;
        tag_q[fill_set][fill_way] <= get_tag(miss_addr_q);
        data_q[fill_set][fill_way] <= bus_req_io.data;
        replace_way_q[fill_set] <= fill_way + way_idx_t'(1);
      end
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_req_cnt <= '0;
      perf_hit_cnt <= '0;
      perf_miss_cnt <= '0;
      perf_miss_cycle_cnt <= '0;
      perf_resp_cnt <= '0;
    end else begin
      if (state_q == IcacheIdle && !response_valid_q && resp_io.valid) begin
        perf_req_cnt <= perf_req_cnt + 1;
        if (get_hit(resp_io.addr, valid_q, tag_q)) begin
          perf_hit_cnt <= perf_hit_cnt + 1;
        end else begin
          perf_miss_cnt <= perf_miss_cnt + 1;
        end
      end
      perf_miss_cycle_cnt <= perf_miss_cycle_cnt + longint'(state_q == IcacheMiss);
      perf_resp_cnt <= perf_resp_cnt + longint'(response_valid_q && resp_io.ack);
    end
  end
`endif

  /* Function */
  function automatic logic get_hit(
    input addr_t addr,
    input logic valid[ICACHE_SET_CNT][ICACHE_ASSOC_SIZE],
    input tag_t tag[ICACHE_SET_CNT][ICACHE_ASSOC_SIZE]
  );
    logic hit;
    hit = 1'b0;
    for (int way = 0; way < ICACHE_ASSOC_SIZE; way++) begin
      hit |= valid[get_set_idx(addr)][way] &&
             tag[get_set_idx(addr)][way] == get_tag(addr);
    end
    return hit;
  endfunction

  function automatic word_t get_hit_line(
    input addr_t addr,
    input logic valid[ICACHE_SET_CNT][ICACHE_ASSOC_SIZE],
    input tag_t tag[ICACHE_SET_CNT][ICACHE_ASSOC_SIZE],
    input word_t data[ICACHE_SET_CNT][ICACHE_ASSOC_SIZE]
  );
    word_t line;
    line = '0;
    for (int way = 0; way < ICACHE_ASSOC_SIZE; way++) begin
      if (valid[get_set_idx(addr)][way] &&
          tag[get_set_idx(addr)][way] == get_tag(addr)) begin
        line = data[get_set_idx(addr)][way];
      end
    end
    return line;
  endfunction

  function automatic instr_word_batch_t line_to_instr_word(input word_t line);
    instr_word_batch_t instr_word;
    for (int i = 0; i < INSTR_CNT; i++) begin
      instr_word[i] = line[32 * i +: 32];
    end
    return instr_word;
  endfunction

  function automatic addr_t align_line_addr(input addr_t addr);
    return addr - addr_t'(addr[LINE_BYTE_LOG_CNT - 1 : 0]);
  endfunction

  function automatic set_idx_t get_set_idx(input addr_t addr);
    return addr[ICACHE_SET_LOG_CNT + LINE_BYTE_LOG_CNT - 1 : LINE_BYTE_LOG_CNT];
  endfunction

  function automatic tag_t get_tag(input addr_t addr);
    return addr[common::XLEN - 1 : ICACHE_SET_LOG_CNT + LINE_BYTE_LOG_CNT];
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "reqs=%0d hits=%0d misses=%0d miss_cycles=%0d responses=%0d busy=%0b state=%0d req=%0b resp=%0b bus=%0b bus_done=%0b\n",
`ifndef SYNTHESIS
          perf_req_cnt,
          perf_hit_cnt,
          perf_miss_cnt,
          perf_miss_cycle_cnt,
          perf_resp_cnt,
`else
          0, 0, 0, 0, 0,
`endif
          state_q != IcacheIdle,
          state_q,
          resp_io.valid,
          response_valid_q,
          bus_req_io.valid,
          bus_req_io.done
        )
      );
      core_log_pkg::file_log(
        "icache",
        $sformatf(
          "state=%0d state_d=%0d req_valid=%0b req_addr=%016h resp_valid=%0b resp_ack=%0b bus_valid=%0b bus_done=%0b miss_addr=%016h\n",
          state_q,
          state_d,
          resp_io.valid,
          resp_io.addr,
          response_valid_q,
          resp_io.ack,
          bus_req_io.valid,
          bus_req_io.done,
          miss_addr_q
        )
      );
    end
  end

endmodule

`endif
