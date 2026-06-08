`ifndef BACKEND_MEM_ADAPTER_SV
`define BACKEND_MEM_ADAPTER_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_backend_pkg.sv"

module mem_adapter
  import common::dbus_req_t;
  import common::dbus_resp_t;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::lsu_lane_t;
  import core_backend_pkg::mem_adapter_rreq_t;
  import core_backend_pkg::mem_adapter_rresp_t;
  import core_backend_pkg::mem_adapter_wreq_t;
  import core_backend_pkg::mem_adapter_wresp_t;
(
    input logic clk_i,
    input logic rst_i,
    // data bus
    input dbus_resp_t dbus_resp_i,
    output dbus_req_t dbus_req_o,
    // read request ports (from load store unit)
    input mem_adapter_rreq_t rreq_i[LSU_CNT - 1 : 0],
    output mem_adapter_rresp_t rresp_o[LSU_CNT - 1 : 0],
    // write request ports (from commit unit)
    input mem_adapter_wreq_t wreq_i,
    output mem_adapter_wresp_t wresp_o
);

  logic busy;
  logic curr_req_store;
  lsu_lane_t curr_lsu_lane;
  dbus_req_t dbus_req_reg;
  mem_adapter_rresp_t rresp_reg[LSU_CNT - 1 : 0];
  mem_adapter_wresp_t wresp_reg;
  logic response_done;
  logic selected_read;
  logic accept_req;
  lsu_lane_t selected_lsu_lane;
  dbus_req_t selected_dbus_req;

  assign dbus_req_o = dbus_req_reg;
  assign response_done = busy && dbus_resp_i.addr_ok && dbus_resp_i.data_ok;
  assign accept_req = !busy && (wreq_i.valid || selected_read);

  always_comb begin : select_driver
    selected_read = 1'b0;
    selected_lsu_lane = '0;
    selected_dbus_req = '0;

    if (wreq_i.valid) begin
      selected_dbus_req = wreq2dreq(wreq_i);
    end else begin
      for (int i = 0; i < LSU_CNT; i++) begin
        if (!selected_read && rreq_i[i].valid) begin
          selected_read = 1'b1;
          selected_lsu_lane = lsu_lane_t'(i);
          selected_dbus_req = rreq2dreq(rreq_i[i]);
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
      for (int i = 0; i < LSU_CNT; i++) rresp_reg[i] <= '0;
      wresp_reg <= '0;
    end else begin
      for (int i = 0; i < LSU_CNT; i++) rresp_reg[i] <= '0;
      wresp_reg <= '0;

      if (response_done) begin
        if (curr_req_store) begin
          wresp_reg.done <= 1'b1;
        end else begin
          rresp_reg[curr_lsu_lane] <= '{ack: 1'b0, done: 1'b1, data: dbus_resp_i.data};
        end
        busy <= 1'b0;
        dbus_req_reg <= '0;
      end else if (accept_req) begin
        if (wreq_i.valid) begin
          wresp_reg.ack <= 1'b1;
        end else begin
          rresp_reg[selected_lsu_lane].ack <= 1'b1;
        end
        busy <= 1'b1;
        curr_req_store <= wreq_i.valid;
        curr_lsu_lane <= selected_lsu_lane;
        dbus_req_reg <= selected_dbus_req;
      end
    end
  end

  always_comb begin : output_driver
    for (int i = 0; i < LSU_CNT; i++) rresp_o[i] = rresp_reg[i];
    wresp_o = wresp_reg;
  end

  function automatic dbus_req_t rreq2dreq(input mem_adapter_rreq_t rreq_i);
    return dbus_req_t
'{valid: rreq_i.valid, addr: rreq_i.addr, size: rreq_i.size, strobe: '0, data: '0}
    ;
  endfunction

  function automatic dbus_req_t wreq2dreq(input mem_adapter_wreq_t wreq_i);
    return dbus_req_t
'{
        valid: wreq_i.valid,
        addr: wreq_i.addr,
        size: wreq_i.size,
        strobe: wreq_i.strobe,
        data: wreq_i.data
    }
    ;
  endfunction

endmodule

`endif
