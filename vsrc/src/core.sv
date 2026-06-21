`ifndef CORE_SV
`define CORE_SV

`ifdef VERILATOR
`include "include/common.sv"
`endif
`include "include/core/core_common_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/interface.sv"
`include "src/frontend.sv"
`include "src/backend.sv"
`include "src/mem_adapter.sv"

/*
 * core
 *
 * Top-level CPU wrapper that connects frontend, backend, and memory adapter to
 * the external memory bus.
 *
 * Timing contract:
 * - Frontend/backend and memory traffic use shared interfaces.
 * - External instruction requests are intentionally unused; instruction and data
 *   cache misses are arbitrated onto the external data bus by mem_adapter.
 * - The top level does not add storage between pipeline stages; ordering and
 *   recovery guarantees are provided by the submodules.
 */
module core
  import common::*;
(
    input  logic       clk_i,
    input  logic       reset_i,
    output ibus_req_t  ireq_o,
    input  ibus_resp_t iresp_i,
    output dbus_req_t  dreq_o,
    input  dbus_resp_t dresp_i,
    input  logic       trint_i,
    input  logic       swint_i,
    input  logic       exint_i
);

  /*************************************************** CPU Implementation Begin */

  frontend_backend_reg frontend_backend_io();
  br_pred_update br_pred_update_io();
  ibus ibus_io();
  dbus dbus_io();

  assign ireq_o = '0;

  frontend frontend_i (
      .clk_i(clk_i),
      .rst_i(reset_i),
      .frontend_backend_reg_src_o(frontend_backend_io),
      .br_pred_update_receive_i(br_pred_update_io),
      .bus_req_io(ibus_io)
  );

  backend backend_i (
      .clk(clk_i),
      .rst(reset_i),
      .dbus_o(dbus_io),
      .instr_packet_i(frontend_backend_io),
      .br_pred_update_o(br_pred_update_io)
  );

  mem_adapter mem_adapter_i (
      .clk(clk_i),
      .rst(reset_i),
      .ibus_resp_io(ibus_io),
      .dbus_resp_io(dbus_io),
      .mem_req_o(dreq_o),
      .mem_resp_o(dresp_i)
  );

  always_ff @(posedge clk_i) begin
    if (!reset_i) begin
      core_log_pkg::file_log(
        "core",
        $sformatf(
          "fb_valid=%b fb_consume=%0d ibus_valid=%0b dbus_valid=%0b mem_valid=%0b mem_addr=%016h\n",
          frontend_backend_io.valid,
          frontend_backend_io.consume_cnt,
          ibus_io.valid,
          dbus_io.valid,
          dreq_o.valid,
          dreq_o.addr
        )
      );
    end
  end

  /***************************************************** CPU Implementation End */

endmodule
`endif
