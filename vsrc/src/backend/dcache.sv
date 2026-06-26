`ifndef DCACHE_SV
`define DCACHE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/interface.sv"
`include "src/backend/interface.sv"
`endif

/*
 * dcache
 *
 * Data cache used by mem_adapter for LSU loads and committed stores.
 *
 * Timing contract:
 * - Hits are accepted in the request cycle and respond one cycle later. Misses
 *   allocate a line and may write back a dirty victim before refilling.
 * - The cache accepts only one CPU request while not busy. It owns the external
 *   bus request until the miss/writeback/refill sequence finishes.
 * - Stores are write-allocate and set the dirty bit on cache hits and fills.
 * - The cache has no speculative knowledge. Stores must only reach it once they
 *   are safe to commit; loads must be drained by the requester on recovery.
 */
module dcache
  import common::dbus_req_t;
  import core_conf_pkg::DCACHE_ASSOC_LOG_SIZE;
  import core_conf_pkg::DCACHE_ASSOC_SIZE;
  import core_conf_pkg::DCACHE_SET_LOG_CNT;
  import core_conf_pkg::DCACHE_SET_CNT;
  import core_conf_pkg::ISSUE_WIDTH;
  import core_conf_pkg::LSU_CNT;
(
    input logic clk,
    input logic rst,
    dcache_rbus.resp read_i,
    dcache_wbus.resp write_i,
    dbus.req dbus_o
);

  typedef logic [DCACHE_SET_LOG_CNT-1 : 0] set_idx_t;
  typedef logic [DCACHE_ASSOC_LOG_SIZE-1 : 0] way_idx_t;
  typedef logic [common::XLEN-DCACHE_SET_LOG_CNT-4 : 0] tag_t;
  typedef enum logic [2:0] {
    DcacheIdle,
    DcacheWriteBack,
    DcacheRefill,
    DcacheBypass,
    DcacheResp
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
  logic valid_q[DCACHE_SET_CNT][DCACHE_ASSOC_SIZE];
  logic dirty_q[DCACHE_SET_CNT][DCACHE_ASSOC_SIZE];
  tag_t tag_q[DCACHE_SET_CNT][DCACHE_ASSOC_SIZE];
  common::word_t data_q[DCACHE_SET_CNT][DCACHE_ASSOC_SIZE];
  way_idx_t replace_way_q[DCACHE_SET_CNT];
  state_e state_q;
  common::word_t hit_data;
  common::word_t dbus_rdata;
  common::word_t cpu_resp_data;
  dbus_req_t selected_req;
  logic selected_valid;
  logic selected_read;
  logic selected_write;
  int selected_port;
  logic pending_read_q;
  logic pending_write_q;
  int pending_port_q;
  common::word_t pending_resp_data_q;
  logic cpu_accept;
  logic cpu_done;
  logic dbus_fire;

`ifndef SYNTHESIS
  longint unsigned perf_read_cnt;
  longint unsigned perf_write_cnt;
  longint unsigned perf_hit_cnt;
  longint unsigned perf_miss_cnt;
  longint unsigned perf_bypass_cnt;
  longint unsigned perf_busy_cycle_cnt;
  longint unsigned perf_dbus_wait_cnt;
`endif

  assign cpu_req = selected_req;
  assign req_store = |cpu_req.strobe;
  assign req_cacheable = cpu_req.addr[31:28] == 4'h8;
  assign cpu_set_idx = set_idx_t'(cpu_req.addr[DCACHE_SET_LOG_CNT+2 : 3]);
  assign cpu_tag = tag_t'(cpu_req.addr[common::XLEN-1 : DCACHE_SET_LOG_CNT+3]);
  assign refill_set_idx = set_idx_t'(refill_req_q.addr[DCACHE_SET_LOG_CNT+2 : 3]);
  assign refill_tag = tag_t'(refill_req_q.addr[common::XLEN-1 : DCACHE_SET_LOG_CNT+3]);
  assign refill_way = replace_way_q[refill_set_idx];
  assign victim_set_idx = refill_set_idx;
  assign cache_busy = state_q != DcacheIdle;
  assign dbus_rdata = dbus_o.data_r;
  assign cpu_resp_data = state_q == DcacheResp ? pending_resp_data_q : dbus_rdata;
  assign cpu_accept = !cache_busy;
  assign cpu_done =
      (state_q inside {DcacheRefill, DcacheBypass} && dbus_fire) ||
      state_q == DcacheResp;
  assign dbus_fire = dbus_o.valid && dbus_o.done;
  assign dbus_o.valid = state_q inside {DcacheWriteBack, DcacheRefill, DcacheBypass};
  assign dbus_o.ack = dbus_o.valid && dbus_o.done;
  assign dbus_o.addr = dbus_req_q.addr;
  assign dbus_o.size = dbus_req_q.size;
  assign dbus_o.strobe = dbus_req_q.strobe;
  assign dbus_o.data_w = dbus_req_q.data;

  always_comb begin : front_select_driver
    // default
    selected_req = '0;
    selected_valid = 1'b0;
    selected_read = 1'b0;
    selected_write = 1'b0;
    selected_port = 0;

    // normal dataflow
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (!selected_valid && write_i.valid[i]) begin
        selected_valid = 1'b1;
        selected_write = 1'b1;
        selected_port = i;
        selected_req = '{
          valid: 1'b1,
          size: common::MSIZE8,
          strobe: common::strobe_t'(write_i.strobe[i]),
          addr: write_i.addr[i],
          data: common::word_t'(write_i.data[i])
        };
      end
    end

    for (int i = 0; i < LSU_CNT; i++) begin
      if (!selected_valid && read_i.valid[i]) begin
        selected_valid = 1'b1;
        selected_read = 1'b1;
        selected_port = i;
        selected_req = '{
          valid: 1'b1,
          size: common::MSIZE8,
          strobe: '0,
          addr: read_i.addr[i],
          data: '0
        };
      end
    end

    // control overwrite
  end : front_select_driver

  always_comb begin : front_resp_driver
    // default
    for (int i = 0; i < LSU_CNT; i++) begin
      read_i.accept[i] = 1'b0;
      read_i.done[i] = 1'b0;
      read_i.data[i] = '0;
    end
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      write_i.done[i] = 1'b0;
    end

    // normal dataflow
    if (selected_read && cpu_accept) begin
      read_i.accept[selected_port] = 1'b1;
    end

    if (cpu_done) begin
      if (cache_busy) begin
        if (pending_read_q) begin
          read_i.done[pending_port_q] = 1'b1;
          read_i.data[pending_port_q] = cpu_resp_data;
        end
        if (pending_write_q) begin
          write_i.done[pending_port_q] = 1'b1;
        end
      end else begin
        if (selected_read) begin
          read_i.done[selected_port] = 1'b1;
          read_i.data[selected_port] = cpu_resp_data;
        end
        if (selected_write) begin
          write_i.done[selected_port] = 1'b1;
        end
      end
    end

    // control overwrite
  end : front_resp_driver

  always_comb begin : cache_req_driver
    // default
    cache_req = cpu_req;

    // normal dataflow
    if (req_cacheable) begin
      cache_req.addr[2:0] = '0;
      cache_req.size = common::MSIZE8;
      cache_req.strobe = '0;
      cache_req.data = '0;
    end

    // control overwrite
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
    // default
    hit = 1'b0;
    hit_way = '0;
    hit_way_mask = '0;
    hit_data = '0;

    // normal dataflow
    for (int i = 0; i < DCACHE_ASSOC_SIZE; i++) begin
      hit_way_mask[i] = req_cacheable && valid_q[cpu_set_idx][i] &&
          tag_q[cpu_set_idx][i] == cpu_tag;
      if (!hit && hit_way_mask[i]) begin
        hit = 1'b1;
        hit_way = way_idx_t'(i);
        hit_data = data_q[cpu_set_idx][i];
      end
    end

    // control overwrite
  end : hit_driver

  always_ff @(posedge clk) begin : cache_driver
    if (rst) begin
      state_q <= DcacheIdle;
      dbus_req_q <= '0;
      refill_req_q <= '0;
      refill_cpu_req_q <= '0;
      refill_store_q <= 1'b0;
      pending_read_q <= 1'b0;
      pending_write_q <= 1'b0;
      pending_port_q <= 0;
      pending_resp_data_q <= '0;
      for (int set = 0; set < DCACHE_SET_CNT; set++) begin
        replace_way_q[set] <= '0;
        for (int way = 0; way < DCACHE_ASSOC_SIZE; way++) begin
          valid_q[set][way] <= 1'b0;
          dirty_q[set][way] <= 1'b0;
          tag_q[set][way] <= '0;
          data_q[set][way] <= '0;
        end
      end
    end else begin
      unique case (state_q)
        DcacheIdle: begin
          if (selected_valid && cpu_accept && req_cacheable && hit) begin
            state_q <= DcacheResp;
            pending_read_q <= selected_read;
            pending_write_q <= selected_write;
            pending_port_q <= selected_port;
            pending_resp_data_q <= hit_data;
            if (req_store) begin
              data_q[cpu_set_idx][hit_way] <= merge_store_data(
                  data_q[cpu_set_idx][hit_way],
                  cpu_req.data,
                  cpu_req.strobe
              );
              dirty_q[cpu_set_idx][hit_way] <= 1'b1;
            end
          end else if (selected_valid && cpu_accept && req_cacheable && !hit) begin
            refill_req_q <= cache_req;
            refill_cpu_req_q <= cpu_req;
            refill_store_q <= req_store;
            pending_read_q <= selected_read;
            pending_write_q <= selected_write;
            pending_port_q <= selected_port;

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
          end else if (selected_valid && cpu_accept && (req_store || !req_cacheable)) begin
            state_q <= DcacheBypass;
            dbus_req_q <= cpu_req;
            pending_read_q <= selected_read;
            pending_write_q <= selected_write;
            pending_port_q <= selected_port;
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
            state_q <= pending_read_q && !read_i.ack[pending_port_q] ? DcacheResp : DcacheIdle;
            dbus_req_q <= '0;
            refill_req_q <= '0;
            refill_cpu_req_q <= '0;
            refill_store_q <= 1'b0;
            pending_read_q <= pending_read_q && !read_i.ack[pending_port_q];
            pending_write_q <= 1'b0;
            pending_resp_data_q <= dbus_rdata;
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
            state_q <= pending_read_q && !read_i.ack[pending_port_q] ? DcacheResp : DcacheIdle;
            dbus_req_q <= '0;
            refill_req_q <= '0;
            refill_cpu_req_q <= '0;
            refill_store_q <= 1'b0;
            pending_read_q <= pending_read_q && !read_i.ack[pending_port_q];
            pending_write_q <= 1'b0;
            pending_resp_data_q <= dbus_rdata;
          end
        end

        DcacheResp: begin
          if ((pending_read_q && read_i.ack[pending_port_q]) ||
              (pending_write_q && write_i.ack[pending_port_q])) begin
            state_q <= DcacheIdle;
            pending_read_q <= 1'b0;
            pending_write_q <= 1'b0;
            pending_resp_data_q <= '0;
          end
        end

        default: begin
          state_q <= DcacheIdle;
          dbus_req_q <= '0;
          refill_req_q <= '0;
          refill_cpu_req_q <= '0;
          refill_store_q <= 1'b0;
          pending_read_q <= 1'b0;
          pending_write_q <= 1'b0;
          pending_resp_data_q <= '0;
        end
      endcase
    end
  end : cache_driver

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin : perf_counter_driver
    if (rst) begin
      perf_read_cnt <= '0;
      perf_write_cnt <= '0;
      perf_hit_cnt <= '0;
      perf_miss_cnt <= '0;
      perf_bypass_cnt <= '0;
      perf_busy_cycle_cnt <= '0;
      perf_dbus_wait_cnt <= '0;
    end else begin
      if (selected_valid && cpu_accept) begin
        perf_read_cnt <= perf_read_cnt + longint'(selected_read);
        perf_write_cnt <= perf_write_cnt + longint'(selected_write);
        perf_hit_cnt <= perf_hit_cnt + longint'(req_cacheable && hit);
        perf_miss_cnt <= perf_miss_cnt + longint'(req_cacheable && !hit);
        perf_bypass_cnt <= perf_bypass_cnt + longint'(!req_cacheable);
      end
      perf_busy_cycle_cnt <= perf_busy_cycle_cnt + longint'(cache_busy);
      perf_dbus_wait_cnt <= perf_dbus_wait_cnt + longint'(dbus_o.valid && !dbus_o.done);
    end
  end : perf_counter_driver
`endif

  always_ff @(posedge clk) begin : log_driver
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "reads=%0d writes=%0d hits=%0d misses=%0d bypass=%0d busy_cycles=%0d dbus_wait=%0d busy=%0b state=%0d selected=%0b read=%0b write=%0b accept=%0b done=%0b hit=%0b dbus=%0b dbus_done=%0b\n",
`ifndef SYNTHESIS
          perf_read_cnt,
          perf_write_cnt,
          perf_hit_cnt,
          perf_miss_cnt,
          perf_bypass_cnt,
          perf_busy_cycle_cnt,
          perf_dbus_wait_cnt,
`else
          0, 0, 0, 0, 0, 0, 0,
`endif
          state_q != DcacheIdle,
          state_q,
          selected_valid,
          selected_read,
          selected_write,
          cpu_accept,
          cpu_done,
          hit,
          dbus_o.valid,
          dbus_o.done
        )
      );
      core_log_pkg::file_log(
        "dcache",
        $sformatf(
          "state=%0d selected_valid=%0b read=%0b write=%0b port=%0d accept=%0b done=%0b hit=%0b cacheable=%0b store=%0b cpu_addr=%016h dbus_valid=%0b dbus_done=%0b dbus_addr=%016h\n",
          state_q,
          selected_valid,
          selected_read,
          selected_write,
          selected_port,
          cpu_accept,
          cpu_done,
          hit,
          req_cacheable,
          req_store,
          cpu_req.addr,
          dbus_o.valid,
          dbus_o.done,
          dbus_o.addr
        )
      );
    end
  end : log_driver

endmodule

`endif
