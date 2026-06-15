`ifndef DCACHE_SV
`define DCACHE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"

module dcache
  import common::dbus_req_t;
  import core_conf_pkg::DCACHE_ASSOC_LOG_SIZE;
  import core_conf_pkg::DCACHE_ASSOC_SIZE;
  import core_conf_pkg::DCACHE_SET_LOG_SIZE;
  import core_conf_pkg::DCACHE_SET_SIZE;
(
    input logic clk_i,
    input logic rst_i,
    bi_com.resp cpu_i,
    bi_com.req dbus_o
);

  typedef logic [DCACHE_SET_LOG_SIZE-1 : 0] set_idx_t;
  typedef logic [DCACHE_ASSOC_LOG_SIZE-1 : 0] way_idx_t;
  typedef logic [common::XLEN-DCACHE_SET_LOG_SIZE-4 : 0] tag_t;
  typedef enum logic [1:0] {
    DcacheIdle,
    DcacheWriteBack,
    DcacheRefill,
    DcacheBypass
  } state_e;

  dbus_req_t cpu_req;
  dbus_req_t cache_req;
  dbus_req_t dbus_req_q;
  dbus_req_t refill_req_q;
  dbus_req_t refill_cpu_req_q;
  set_idx_t cpu_set_idx;
  set_idx_t refill_set_idx;
  set_idx_t victim_set_idx;
  tag_t cpu_tag;
  tag_t refill_tag;
  way_idx_t hit_way;
  way_idx_t refill_way;
  logic req_store;
  logic req_cacheable;
  logic refill_store_q;
  logic cache_busy;
  logic hit;
  logic [DCACHE_ASSOC_SIZE-1 : 0] hit_way_mask;
  logic valid_q[DCACHE_SET_SIZE][DCACHE_ASSOC_SIZE];
  logic dirty_q[DCACHE_SET_SIZE][DCACHE_ASSOC_SIZE];
  tag_t tag_q[DCACHE_SET_SIZE][DCACHE_ASSOC_SIZE];
  common::word_t data_q[DCACHE_SET_SIZE][DCACHE_ASSOC_SIZE];
  way_idx_t replace_way_q[DCACHE_SET_SIZE];
  state_e state_q;
  common::word_t hit_data;
  common::word_t dbus_rdata;
  logic dbus_fire;
  logic hit_event;
  logic miss_event;
  logic [63:0] hit_cnt_q;
  logic [63:0] miss_cnt_q;

  assign cpu_req = dbus_req_t'(cpu_i.req_data);
  assign req_store = |cpu_req.strobe;
  assign req_cacheable = cpu_req.addr[31:28] == 4'h8;
  assign cpu_set_idx = set_idx_t'(cpu_req.addr[DCACHE_SET_LOG_SIZE+2 : 3]);
  assign cpu_tag = tag_t'(cpu_req.addr[common::XLEN-1 : DCACHE_SET_LOG_SIZE+3]);
  assign refill_set_idx = set_idx_t'(refill_req_q.addr[DCACHE_SET_LOG_SIZE+2 : 3]);
  assign refill_tag = tag_t'(refill_req_q.addr[common::XLEN-1 : DCACHE_SET_LOG_SIZE+3]);
  assign refill_way = replace_way_q[refill_set_idx];
  assign victim_set_idx = refill_set_idx;
  assign cache_busy = state_q != DcacheIdle;
  assign dbus_rdata = common::word_t'(dbus_o.resp_data);
  assign dbus_fire = cache_busy && dbus_o.done;
  assign hit_event = cpu_i.valid && cpu_i.accept && req_cacheable && hit;
  assign miss_event = cpu_i.valid && cpu_i.accept && req_cacheable && !hit;

  assign cpu_i.accept = !cache_busy;
  assign cpu_i.done = cpu_i.valid &&
      ((!cache_busy && req_cacheable && hit) ||
       (state_q inside {DcacheRefill, DcacheBypass} && dbus_fire));
  assign cpu_i.resp_data = (!cache_busy && req_cacheable && hit) ? hit_data :
                                                                              dbus_rdata;

  assign dbus_o.valid = cache_busy;
  assign dbus_o.req_data = dbus_req_q;

  always_comb begin : cache_req_driver
    cache_req = cpu_req;
    if (req_cacheable) begin
      cache_req.addr[2:0] = '0;
      cache_req.size = common::MSIZE8;
      cache_req.strobe = '0;
      cache_req.data = '0;
    end
  end : cache_req_driver

  function automatic common::word_t merge_store_data(
      input common::word_t old_data,
      input common::word_t store_data,
      input common::strobe_t strobe
  );
    common::word_t merged_data;

    merged_data = old_data;
    for (int i = 0; i < 8; i++) begin
      if (strobe[i]) begin
        merged_data[i*8+:8] = store_data[i*8+:8];
      end
    end
    return merged_data;
  endfunction

  function automatic dbus_req_t make_writeback_req(
      input set_idx_t set_idx,
      input tag_t tag,
      input common::word_t data
  );
    dbus_req_t writeback_req;

    writeback_req = '0;
    writeback_req.valid = 1'b1;
    writeback_req.addr = {tag, set_idx, 3'b000};
    writeback_req.size = common::MSIZE8;
    writeback_req.strobe = '1;
    writeback_req.data = data;
    return writeback_req;
  endfunction

  always_comb begin : hit_driver
    hit = 1'b0;
    hit_way = '0;
    hit_way_mask = '0;
    hit_data = '0;

    for (int i = 0; i < DCACHE_ASSOC_SIZE; i++) begin
      hit_way_mask[i] = req_cacheable && valid_q[cpu_set_idx][i] &&
          tag_q[cpu_set_idx][i] == cpu_tag;
      if (!hit && hit_way_mask[i]) begin
        hit = 1'b1;
        hit_way = way_idx_t'(i);
        hit_data = data_q[cpu_set_idx][i];
      end
    end
  end : hit_driver

  always_ff @(posedge clk_i) begin : cache_driver
    if (rst_i) begin
      state_q <= DcacheIdle;
      dbus_req_q <= '0;
      refill_req_q <= '0;
      refill_cpu_req_q <= '0;
      refill_store_q <= 1'b0;
      hit_cnt_q <= '0;
      miss_cnt_q <= '0;
      for (int set = 0; set < DCACHE_SET_SIZE; set++) begin
        replace_way_q[set] <= '0;
        for (int way = 0; way < DCACHE_ASSOC_SIZE; way++) begin
          valid_q[set][way] <= 1'b0;
          dirty_q[set][way] <= 1'b0;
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
        DcacheIdle: begin
          if (cpu_i.valid && cpu_i.accept && req_cacheable && req_store && hit) begin
            data_q[cpu_set_idx][hit_way] <= merge_store_data(
                data_q[cpu_set_idx][hit_way],
                cpu_req.data,
                cpu_req.strobe
            );
            dirty_q[cpu_set_idx][hit_way] <= 1'b1;
          end else if (cpu_i.valid && cpu_i.accept && req_cacheable && !hit) begin
            refill_req_q <= cache_req;
            refill_cpu_req_q <= cpu_req;
            refill_store_q <= req_store;

            if (valid_q[cpu_set_idx][replace_way_q[cpu_set_idx]] &&
                dirty_q[cpu_set_idx][replace_way_q[cpu_set_idx]]) begin
              state_q <= DcacheWriteBack;
              dbus_req_q <= make_writeback_req(
                  cpu_set_idx,
                  tag_q[cpu_set_idx][replace_way_q[cpu_set_idx]],
                  data_q[cpu_set_idx][replace_way_q[cpu_set_idx]]
              );
            end else begin
              state_q <= DcacheRefill;
              dbus_req_q <= cache_req;
            end
          end else if (cpu_i.valid && cpu_i.accept && (req_store || !req_cacheable)) begin
            state_q <= DcacheBypass;
            dbus_req_q <= cpu_req;
          end
        end

        DcacheWriteBack: begin
          if (dbus_fire) begin
            dirty_q[victim_set_idx][refill_way] <= 1'b0;
            state_q <= DcacheRefill;
            dbus_req_q <= refill_req_q;
          end
        end

        DcacheRefill: begin
          if (dbus_fire) begin
            state_q <= DcacheIdle;
            dbus_req_q <= '0;
            refill_req_q <= '0;
            refill_cpu_req_q <= '0;
            refill_store_q <= 1'b0;
            valid_q[refill_set_idx][refill_way] <= 1'b1;
            dirty_q[refill_set_idx][refill_way] <= refill_store_q;
            tag_q[refill_set_idx][refill_way] <= refill_tag;
            data_q[refill_set_idx][refill_way] <= refill_store_q ?
                merge_store_data(dbus_rdata, refill_cpu_req_q.data, refill_cpu_req_q.strobe) :
                dbus_rdata;
            replace_way_q[refill_set_idx] <= replace_way_q[refill_set_idx] + 1'b1;
          end
        end

        DcacheBypass: begin
          if (dbus_fire) begin
            state_q <= DcacheIdle;
            dbus_req_q <= '0;
            refill_req_q <= '0;
            refill_cpu_req_q <= '0;
            refill_store_q <= 1'b0;
          end
        end

        default: begin
          state_q <= DcacheIdle;
          dbus_req_q <= '0;
          refill_req_q <= '0;
          refill_cpu_req_q <= '0;
          refill_store_q <= 1'b0;
        end
      endcase
    end
  end : cache_driver

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("dcache", $sformatf(
                           "rst=%0b cpu_valid=%0b cpu_accept=%0b cpu_done=%0b addr=%016h store=%0b set=%0d hit=%0b hit_way=%0d hit_cnt=%0d miss_cnt=%0d state=%0d refill_store=%0b dbus_valid=%0b dbus_req_valid=%0b dbus_accept=%0b dbus_done=%0b dbus_addr=%016h dbus_strobe=%02h refill_way=%0d dirty=%0b rdata=%016h\n",
                           rst_i,
                           cpu_i.valid,
                           cpu_i.accept,
                           cpu_i.done,
                           cpu_req.addr,
                           req_store,
                           cpu_set_idx,
                           hit,
                           hit_way,
                           hit_cnt_q,
                           miss_cnt_q,
                           state_q,
                           refill_store_q,
                           dbus_o.valid,
                           dbus_req_q.valid,
                           dbus_o.accept,
                           dbus_o.done,
                           dbus_req_q.addr,
                           dbus_req_q.strobe,
                           refill_way,
                           dirty_q[refill_set_idx][refill_way],
                           dbus_rdata
                           ));
    core_log_pkg::perf_log("dcache", $sformatf(
                           "hit=%0d miss=%0d cpu_valid=%0b cpu_accept=%0b cpu_done=%0b busy=%0b state=%0d store=%0b dbus_valid=%0b dbus_done=%0b\n",
                           hit_cnt_q,
                           miss_cnt_q,
                           cpu_i.valid,
                           cpu_i.accept,
                           cpu_i.done,
                           cache_busy,
                           state_q,
                           req_store,
                           dbus_o.valid,
                           dbus_o.done
                           ));
  end

endmodule

`endif
