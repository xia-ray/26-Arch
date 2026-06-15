`ifndef ICACHE_SV
`define ICACHE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"

module icache
  import common::ibus_req_t;
  import common::dbus_req_t;
  import core_conf_pkg::ICACHE_ASSOC_LOG_SIZE;
  import core_conf_pkg::ICACHE_ASSOC_SIZE;
  import core_conf_pkg::ICACHE_HIT_LATENCY;
  import core_conf_pkg::ICACHE_SET_LOG_SIZE;
  import core_conf_pkg::ICACHE_SET_SIZE;
(
    input logic clk_i,
    input logic rst_i,
    bi_com.resp cpu_i,
    bi_com.req dbus_o
);

  typedef logic [ICACHE_SET_LOG_SIZE-1 : 0] set_idx_t;
  typedef logic [ICACHE_ASSOC_LOG_SIZE-1 : 0] way_idx_t;
  typedef logic [common::XLEN-ICACHE_SET_LOG_SIZE-3 : 0] tag_t;
  typedef logic [$clog2(ICACHE_HIT_LATENCY+1)-1 : 0] hit_delay_t;
  typedef enum logic [1:0] {
    IcacheIdle,
    IcacheHitResp,
    IcacheMiss
  } state_e;

  ibus_req_t cpu_req;
  ibus_req_t miss_req_q;
  dbus_req_t miss_dbus_req;
  set_idx_t cpu_set_idx;
  set_idx_t miss_set_idx;
  tag_t cpu_tag;
  tag_t miss_tag;
  way_idx_t hit_way;
  way_idx_t refill_way;
  logic req_cacheable;
  logic cache_busy;
  logic hit;
  logic [ICACHE_ASSOC_SIZE-1 : 0] hit_way_mask;
  logic valid_q[ICACHE_SET_SIZE][ICACHE_ASSOC_SIZE];
  tag_t tag_q[ICACHE_SET_SIZE][ICACHE_ASSOC_SIZE];
  common::word_t data_q[ICACHE_SET_SIZE][ICACHE_ASSOC_SIZE];
  way_idx_t replace_way_q[ICACHE_SET_SIZE];
  state_e state_q;
  hit_delay_t hit_delay_q;
  common::u32 hit_data;
  common::u32 resp_data_q;
  common::word_t dbus_rdata;
  logic dbus_fire;
  logic hit_event;
  logic miss_event;
  logic [63:0] hit_cnt_q;
  logic [63:0] miss_cnt_q;

  assign cpu_req = ibus_req_t'(cpu_i.req_data);
  assign req_cacheable = cpu_req.addr[31:28] == 4'h8;
  assign cpu_set_idx = set_idx_t'(cpu_req.addr[ICACHE_SET_LOG_SIZE+2 : 3]);
  assign cpu_tag = tag_t'(cpu_req.addr[common::XLEN-1 : ICACHE_SET_LOG_SIZE+3]);
  assign miss_set_idx = set_idx_t'(miss_req_q.addr[ICACHE_SET_LOG_SIZE+2 : 3]);
  assign miss_tag = tag_t'(miss_req_q.addr[common::XLEN-1 : ICACHE_SET_LOG_SIZE+3]);
  assign refill_way = replace_way_q[miss_set_idx];
  assign cache_busy = state_q != IcacheIdle;
  assign dbus_rdata = common::word_t'(dbus_o.resp_data);
  assign dbus_fire = state_q == IcacheMiss && dbus_o.done;
  assign hit_event = cpu_i.valid && cpu_i.accept && req_cacheable && hit;
  assign miss_event = cpu_i.valid && cpu_i.accept && req_cacheable && !hit;

  assign cpu_i.accept = !cache_busy;
  assign cpu_i.done = cpu_i.valid &&
      ((state_q == IcacheHitResp && hit_delay_q == '0) || dbus_fire);
  assign cpu_i.resp_data = state_q == IcacheHitResp ? resp_data_q :
                                                      instr_from_line(dbus_rdata, miss_req_q.addr);

  always_comb begin : miss_req_driver
    miss_dbus_req = '0;
    miss_dbus_req.valid = 1'b1;
    miss_dbus_req.addr = {miss_req_q.addr[common::XLEN-1 : 3], 3'b000};
    miss_dbus_req.size = common::MSIZE8;
  end

  assign dbus_o.valid = state_q == IcacheMiss;
  assign dbus_o.req_data = miss_dbus_req;

  always_comb begin : hit_driver
    hit = 1'b0;
    hit_way = '0;
    hit_way_mask = '0;
    hit_data = '0;

    for (int i = 0; i < ICACHE_ASSOC_SIZE; i++) begin
      hit_way_mask[i] = req_cacheable && valid_q[cpu_set_idx][i] &&
          tag_q[cpu_set_idx][i] == cpu_tag;
      if (!hit && hit_way_mask[i]) begin
        hit = 1'b1;
        hit_way = way_idx_t'(i);
        hit_data = instr_from_line(data_q[cpu_set_idx][i], cpu_req.addr);
      end
    end
  end : hit_driver

  always_ff @(posedge clk_i) begin : cache_driver
    if (rst_i) begin
      state_q <= IcacheIdle;
      miss_req_q <= '0;
      resp_data_q <= '0;
      hit_delay_q <= '0;
      hit_cnt_q <= '0;
      miss_cnt_q <= '0;
      for (int set = 0; set < ICACHE_SET_SIZE; set++) begin
        replace_way_q[set] <= '0;
        for (int way = 0; way < ICACHE_ASSOC_SIZE; way++) begin
          valid_q[set][way] <= 1'b0;
          tag_q[set][way] <= '0;
          data_q[set][way] <= '0;
        end
      end
    end else begin
      if (hit_event) begin
        hit_cnt_q <= hit_cnt_q + 64'd1;
      end
      if (miss_event) begin
        miss_cnt_q <= miss_cnt_q + 64'd1;
      end

      unique case (state_q)
        IcacheIdle: begin
          if (cpu_i.valid && cpu_i.accept && req_cacheable && hit) begin
            state_q <= IcacheHitResp;
            resp_data_q <= hit_data;
            hit_delay_q <= hit_delay_t'(ICACHE_HIT_LATENCY - 1);
          end else if (cpu_i.valid && cpu_i.accept) begin
            state_q <= IcacheMiss;
            miss_req_q <= cpu_req;
          end
        end

        IcacheHitResp: begin
          if (hit_delay_q != '0) begin
            hit_delay_q <= hit_delay_q - 1'b1;
          end else begin
            state_q <= IcacheIdle;
            resp_data_q <= '0;
          end
        end

        IcacheMiss: begin
          if (dbus_fire) begin
            state_q <= IcacheIdle;
            miss_req_q <= '0;

            if (miss_req_q.addr[31:28] == 4'h8) begin
              valid_q[miss_set_idx][refill_way] <= 1'b1;
              tag_q[miss_set_idx][refill_way] <= miss_tag;
              data_q[miss_set_idx][refill_way] <= dbus_rdata;
              replace_way_q[miss_set_idx] <= replace_way_q[miss_set_idx] + 1'b1;
            end
          end
        end

        default: begin
          state_q <= IcacheIdle;
          miss_req_q <= '0;
          resp_data_q <= '0;
          hit_delay_q <= '0;
        end
      endcase
    end
  end : cache_driver

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("icache", $sformatf(
                           "rst=%0b cpu_valid=%0b cpu_accept=%0b cpu_done=%0b addr=%016h set=%0d hit=%0b hit_way=%0d hit_cnt=%0d miss_cnt=%0d state=%0d hit_delay=%0d dbus_valid=%0b dbus_req_valid=%0b dbus_accept=%0b dbus_done=%0b dbus_addr=%016h refill_way=%0d rdata=%016h\n",
                           rst_i,
                           cpu_i.valid,
                           cpu_i.accept,
                           cpu_i.done,
                           cpu_req.addr,
                           cpu_set_idx,
                           hit,
                           hit_way,
                           hit_cnt_q,
                           miss_cnt_q,
                           state_q,
                           hit_delay_q,
                           dbus_o.valid,
                           miss_req_q.valid,
                           dbus_o.accept,
                           dbus_o.done,
                           miss_req_q.addr,
                           refill_way,
                           dbus_rdata
                           ));
    core_log_pkg::perf_log("icache", $sformatf(
                           "hit=%0d miss=%0d cpu_valid=%0b cpu_accept=%0b cpu_done=%0b busy=%0b state=%0d dbus_valid=%0b dbus_done=%0b\n",
                           hit_cnt_q,
                           miss_cnt_q,
                           cpu_i.valid,
                           cpu_i.accept,
                           cpu_i.done,
                           cache_busy,
                           state_q,
                           dbus_o.valid,
                           dbus_o.done
                           ));
  end

  function automatic common::u32 instr_from_line(input common::word_t line, input common::addr_t addr);
    return addr[2] ? line[63:32] : line[31:0];
  endfunction

endmodule

`endif
