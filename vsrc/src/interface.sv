`ifndef INTERFACE_SV
`define INTERFACE_SV

`ifdef VERILATOR
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`endif

/*
 * Handshake convention:
 * - Ordered instruction batches use valid_cnt and consume_cnt. The valid
 *   packets are lanes [0:valid_cnt-1], and consume_cnt consumes a prefix of
 *   that compact list.
 * - valid/consume masks are for scalar packets or explicitly documented lane
 *   masks. An ordered instruction-batch mask must not use consume_cnt.
 */

/**
 * frontend-backend pipeline register.
 *
 * Within one batch, lower indices correspond to older/lower-address
 * instructions and must preserve program order.
 * valid_cnt and consume_cnt describe a compact ordered packet list:
 * instr_packet[0:valid_cnt-1] are valid.
 * flush & flush_info should be relayed up the pipeline to the pc.
 */
interface frontend_backend_reg;
  core_common_pkg::issue_size_t valid_cnt;
  core_common_pkg::instr_packet_t instr_packet[core_conf_pkg::ISSUE_WIDTH];
  core_common_pkg::issue_size_t consume_cnt;
  logic flush;
  core_common_pkg::flush_info_t flush_info;

  modport src (
    output valid_cnt,
    output instr_packet,
    input consume_cnt,
    input flush,
    input flush_info
  );

  modport dst (
    input valid_cnt,
    input instr_packet,
    output consume_cnt,
    output flush,
    output flush_info
  );

`ifndef SYNTHESIS
  always_comb begin
    if (!$isunknown({consume_cnt, valid_cnt, flush})) begin
      assert (consume_cnt <= valid_cnt || flush)
        else $error("frontend_backend_reg consumed more packets than valid_cnt");
    end
  end
`endif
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
