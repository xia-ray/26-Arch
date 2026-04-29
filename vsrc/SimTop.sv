`ifdef VERILATOR
`include "include/common.sv"
`include "include/csr.sv"

`include "include/core.sv"
`include "src/pc.sv"
`include "src/mmu_tlb.sv"
`include "src/mmu_frontend.sv"
`include "src/mmu_ptw.sv"
`include "src/mmu_backend.sv"
`include "src/mmu.sv"
`include "src/ifu.sv"
`include "src/if_stage.sv"
`include "src/id_stage.sv"
`include "src/ex_stage.sv"
`include "src/ls_stage.sv"
`include "src/wb_stage.sv"
`include "src/core.sv"
`include "src/preg.sv"
`include "src/sig.sv"
`include "src/rd_sig.sv"
`include "src/int_sig.sv"
`include "src/idu.sv"
`include "src/rf.sv"
`include "src/csrf.sv"
`include "src/exu.sv"
`include "src/dru.sv"
`include "src/alu.sv"
`include "src/mul.sv"
`include "src/div.sv"
`include "src/lsu.sv"
`include "src/wbu.sv"
`include "src/hdu.sv"
`include "src/fwd.sv"
`include "src/bru.sv"
`include "src/exc.sv"

`include "util/IBusToCBus.sv"
`include "util/DBusToCBus.sv"
`include "util/CBusArbiter.sv"

module SimTop import common::*;(
  input         clock,
  input         reset,
  input  [63:0] io_logCtrl_log_begin,
  input  [63:0] io_logCtrl_log_end,
  input  [63:0] io_logCtrl_log_level,
  input         io_perfInfo_clean,
  input         io_perfInfo_dump,
  output        io_uart_out_valid,
  output [7:0]  io_uart_out_ch,
  output        io_uart_in_valid,
  input  [7:0]  io_uart_in_ch
);

    cbus_req_t  oreq;
    cbus_resp_t oresp;
    logic trint, swint, exint;

    ibus_req_t  ireq;
    ibus_resp_t iresp;
    dbus_req_t  dreq;
    dbus_resp_t dresp;
    cbus_req_t  icreq,  dcreq;
    cbus_resp_t icresp, dcresp;

    core core(
      .clk(clock), .reset, .ireq, .iresp, .dreq, .dresp, .trint, .swint, .exint
    );

    IBusToCBus icvt(.*);
    DBusToCBus dcvt(.*);
    CBusArbiter mux(
        .clk(clock), .reset,
        .ireqs({icreq, dcreq}),
        .iresps({icresp, dcresp}),
        .*
    );

    RAMHelper2 ram(
        .clk(clock), .reset, .oreq, .oresp, .trint, .swint, .exint
    );

    assign {io_uart_out_valid, io_uart_out_ch, io_uart_in_valid} = '0;

endmodule
`endif
