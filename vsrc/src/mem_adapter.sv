`ifndef BACKEND_MEM_ADAPTER_SV
`define BACKEND_MEM_ADAPTER_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"
`include "src/icache.sv"
`include "src/dcache.sv"

module mem_adapter
  import common::ibus_req_t;
  import common::dbus_req_t;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::lsu_lane_t;
  import core_backend_pkg::mem_adapter_rreq_t;
  import core_backend_pkg::mem_adapter_rresp_t;
  import core_backend_pkg::mem_adapter_wreq_t;
(
    input logic clk_i,
    input logic rst_i,
    bi_com.resp ibus_i,
    bi_com.req ibus_o,
    bi_com.req dbus_o,
    bi_com.resp read_i[LSU_CNT - 1 : 0],
    bi_com.resp write_i
);

  logic busy;
  logic curr_req_store;
  lsu_lane_t curr_lsu_lane;
  dbus_req_t dbus_req_reg;
  logic response_done;
  logic selected_read;
  logic accept_req;
  logic cache_accept;
  lsu_lane_t selected_lsu_lane;
  ibus_req_t ibus_req;
  dbus_req_t selected_dbus_req;
  bi_com #(
      .ReqT (common::dbus_req_t),
      .RespT(common::word_t)
  ) dcache_com ();
  bi_com #(
      .ReqT (common::ibus_req_t),
      .RespT(common::u32)
  ) icache_com ();
  mem_adapter_rreq_t rreq[LSU_CNT - 1 : 0];
  logic read_valid[LSU_CNT - 1 : 0];
  mem_adapter_wreq_t wreq;
  mem_adapter_rresp_t dbus_rresp;

  icache icache_i (
      .clk_i (clk_i),
      .rst_i (rst_i),
      .cpu_i (icache_com),
      .ibus_o(ibus_o)
  );

  dcache dcache_i (
      .clk_i (clk_i),
      .rst_i (rst_i),
      .cpu_i (dcache_com),
      .dbus_o(dbus_o)
  );

  assign ibus_req = ibus_req_t'(ibus_i.req_data);
  assign icache_com.valid = ibus_i.valid;
  assign icache_com.req_data = ibus_req;
  assign ibus_i.accept = icache_com.accept;
  assign ibus_i.done = icache_com.done;
  assign ibus_i.resp_data = common::u32'(icache_com.resp_data);

  assign dcache_com.valid = busy;
  assign dcache_com.req_data = dbus_req_reg;
  assign dbus_rresp = mem_adapter_rresp_t'(dcache_com.resp_data);
  assign response_done = busy && dcache_com.done;
  assign cache_accept = dcache_com.accept;
  assign accept_req = !busy && cache_accept && (write_i.valid || selected_read);
  assign wreq = mem_adapter_wreq_t'(write_i.req_data);

  for (genvar i = 0; i < LSU_CNT; i++) begin : gen_read_com
    assign rreq[i] = mem_adapter_rreq_t'(read_i[i].req_data);
    assign read_valid[i] = read_i[i].valid;
    assign read_i[i].accept = accept_req && !write_i.valid && selected_read &&
        selected_lsu_lane == lsu_lane_t'(i);
    assign read_i[i].done = response_done && !curr_req_store && curr_lsu_lane == lsu_lane_t'(i);
    assign read_i[i].resp_data = dbus_rresp;
  end

  assign write_i.accept = accept_req && write_i.valid;
  assign write_i.done = response_done && curr_req_store;
  assign write_i.resp_data = 1'b0;

  always_comb begin : select_driver
    selected_read = 1'b0;
    selected_lsu_lane = '0;
    selected_dbus_req = '0;

    if (write_i.valid) begin
      selected_dbus_req = wreq2dreq(wreq);
    end else begin
      for (int i = 0; i < LSU_CNT; i++) begin
        if (!selected_read && read_valid[i]) begin
          selected_read = 1'b1;
          selected_lsu_lane = lsu_lane_t'(i);
          selected_dbus_req = rreq2dreq(rreq[i]);
        end
      end
    end
  end

  always_ff @(posedge clk_i) begin : arbiter
    if (rst_i) begin
      busy <= 1'b0;
      curr_req_store <= 1'b0;
      curr_lsu_lane <= '0;
      dbus_req_reg <= '0;
    end else begin
      if (response_done) begin
        busy <= 1'b0;
        dbus_req_reg <= '0;
      end else if (accept_req) begin
        busy <= 1'b1;
        curr_req_store <= write_i.valid;
        curr_lsu_lane <= selected_lsu_lane;
        dbus_req_reg <= selected_dbus_req;
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("mem_adapter", $sformatf(
                           "rst=%0b ibus_valid=%0b ibus_accept=%0b ibus_done=%0b ibus_addr=%016h busy=%0b store=%0b lane=%0d cache_accept=%0b cache_done=%0b dbus_valid=%0b dbus_accept=%0b dbus_done=%0b accept_req=%0b response_done=%0b write_valid=%0b write_accept=%0b write_done=%0b selected_read=%0b selected_lane=%0d addr=%016h size=%0d strobe=%02h data=%016h rdata=%016h\n",
                           rst_i,
                           ibus_i.valid,
                           ibus_i.accept,
                           ibus_i.done,
                           ibus_req.addr,
                           busy,
                           curr_req_store,
                           curr_lsu_lane,
                           cache_accept,
                           dcache_com.done,
                           dbus_o.valid,
                           dbus_o.accept,
                           dbus_o.done,
                           accept_req,
                           response_done,
                           write_i.valid,
                           write_i.accept,
                           write_i.done,
                           selected_read,
                           selected_lsu_lane,
                           dbus_req_reg.addr,
                           dbus_req_reg.size,
                           dbus_req_reg.strobe,
                           dbus_req_reg.data,
                           dbus_rresp
                           ));
  end

  function automatic dbus_req_t rreq2dreq(input mem_adapter_rreq_t rreq_i);
    return dbus_req_t
'{valid: 1'b1, addr: rreq_i.addr, size: rreq_i.size, strobe: '0, data: '0}
    ;
  endfunction

  function automatic dbus_req_t wreq2dreq(input mem_adapter_wreq_t wreq_i);
    return dbus_req_t
'{valid: 1'b1, addr: wreq_i.addr, size: wreq_i.size, strobe: wreq_i.strobe, data: wreq_i.data}
    ;
  endfunction

endmodule

`endif
