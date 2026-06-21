`ifndef INTERFACE_SV
`define INTERFACE_SV

`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"

/**
 * frontend-backend pipeline register.
 *
 * Within one batch, lower indices correspond to older/lower-address
 * instructions and must preserve program order.
 * flush & flush_info should be relayed up the pipeline to the pc.
 */
interface frontend_backend_reg;
  logic[core_conf_pkg::ISSUE_WIDTH - 1 : 0] valid;
  core_common_pkg::instr_packet_t instr_packet[core_conf_pkg::ISSUE_WIDTH];
  logic[core_conf_pkg::ISSUE_LOG_WIDTH : 0] consume_cnt;
  logic flush;
  core_common_pkg::flush_info_t flush_info;

  modport src (
    output valid,
    output instr_packet,
    input consume_cnt,
    input flush,
    input flush_info
  );

  modport dst (
    input valid,
    input instr_packet,
    output consume_cnt,
    output flush,
    output flush_info
  );
endinterface // frontend_backend_reg

interface ibus;
  logic valid, done, ack;
  common::addr_t addr;
  common::word_t data;

  modport req (
    output valid,
    output addr,
    output ack,
    input done,
    input data
  );

  modport resp (
    input valid,
    input addr,
    input ack,
    output done,
    output data
  );
endinterface // ibus

/**
 * Request/response channel for backend memory reads and writes.
 */
interface dbus;
  logic valid;
  logic ack;
  common::addr_t addr;
  common::msize_t size;
  common::strobe_t strobe;
  common::word_t data_w;
  logic done;
  common::word_t data_r;

  modport req(
    output valid,
    output ack,
    output addr,
    output size,
    output strobe,
    output data_w,
    input done,
    input data_r
  );

  modport resp(
    input valid,
    input ack,
    input addr,
    input size,
    input strobe,
    input data_w,
    output done,
    output data_r
  );
endinterface // dbus

interface br_pred_update;
  logic valid;
  core_common_pkg::br_packet_t br_packet;

  modport emit (
    output valid,
    output br_packet
  );

  modport receive (
    input valid,
    input br_packet
  );
endinterface // br_pred_update

`endif
