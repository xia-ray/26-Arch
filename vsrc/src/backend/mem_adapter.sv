`ifndef __BACKEND_MEM_ADAPTER_SV
`define __BACKEND_MEM_ADAPTER_SV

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
  input clk, rst,
  // data bus
  input dbus_resp_t dbus_resp,
  output dbus_req_t dbus_req,
  // read request ports (from load store unit)
  input mem_adapter_rreq_t rreq[LSU_CNT - 1 : 0],
  output mem_adapter_rresp_t rresp[LSU_CNT - 1 : 0],
  // write request ports (from commit unit)
  input mem_adapter_wreq_t wreq,
  output mem_adapter_wresp_t wresp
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

assign dbus_req = dbus_req_reg;
assign response_done = busy && dbus_resp.addr_ok && dbus_resp.data_ok;
assign accept_req = !busy && (wreq.valid || selected_read);

always_comb begin : select_driver
  selected_read = 1'b0;
  selected_lsu_lane = '0;
  selected_dbus_req = '0;

  if (wreq.valid) begin
    selected_dbus_req = wreq2dreq(wreq);
  end else begin
    for (int i = 0; i < LSU_CNT; i++) begin
      if (!selected_read && rreq[i].valid) begin
        selected_read = 1'b1;
        selected_lsu_lane = lsu_lane_t'(i);
        selected_dbus_req = rreq2dreq(rreq[i]);
      end
    end
  end
end

always_ff @(posedge clk) begin : arbiter
  if (rst) begin
    busy <= 1'b0;
    curr_req_store <= 1'b0;
    curr_lsu_lane <= '0;
    dbus_req_reg <= '0;
    for (int i = 0; i < LSU_CNT; i++)
      rresp_reg[i] <= '0;
    wresp_reg <= '0;
  end else begin
    for (int i = 0; i < LSU_CNT; i++)
      rresp_reg[i] <= '0;
    wresp_reg <= '0;

    if (response_done) begin
      if (curr_req_store) begin
        wresp_reg.done <= 1'b1;
      end else begin
        rresp_reg[curr_lsu_lane] <= '{
          ack: 1'b0,
          done: 1'b1,
          data: dbus_resp.data
        };
      end
      busy <= 1'b0;
      dbus_req_reg <= '0;
    end else if (accept_req) begin
      if (wreq.valid) begin
        wresp_reg.ack <= 1'b1;
      end else begin
        rresp_reg[selected_lsu_lane].ack <= 1'b1;
      end
      busy <= 1'b1;
      curr_req_store <= wreq.valid;
      curr_lsu_lane <= selected_lsu_lane;
      dbus_req_reg <= selected_dbus_req;
    end
  end
end

always_comb begin : output_driver
  for (int i = 0; i < LSU_CNT; i++)
    rresp[i] = rresp_reg[i];
  wresp = wresp_reg;
end

function automatic dbus_req_t rreq2dreq(input mem_adapter_rreq_t rreq);
  return dbus_req_t'{
    valid: rreq.valid,
    addr: rreq.addr,
    size: rreq.size,
    strobe: '0,
    data: '0
  };
endfunction

function automatic dbus_req_t wreq2dreq(input mem_adapter_wreq_t wreq);
  return dbus_req_t'{
    valid: wreq.valid,
    addr: wreq.addr,
    size: wreq.size,
    strobe: wreq.strobe,
    data: wreq.data
  };
endfunction

endmodule

`endif
