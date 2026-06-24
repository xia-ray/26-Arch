`ifndef MEM_ADAPTER_SV
`define MEM_ADAPTER_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_log_pkg.sv"

`include "src/interface.sv"
`endif

module mem_adapter
  import common::dbus_req_t;
(
    input logic clk, rst,
    // to icache
    ibus.resp ibus_resp_io,
    // to dcache
    dbus.resp dbus_resp_io,
    // memory bus
    output common::dbus_req_t mem_req_o,
    input common::dbus_resp_t mem_resp_o
);

  typedef enum logic [1:0] {
    MemOwnerNone,
    MemOwnerIbus,
    MemOwnerDbus
  } mem_owner_e;

  mem_owner_e owner_d, owner_q;
  dbus_req_t req_d, req_q;
  logic addr_pending_d, addr_pending_q;

  always_comb begin
    mem_owner_e selected_owner;
    dbus_req_t selected_req;
    logic selected_valid;
    logic selected_done;
    logic owner_done;

    // default
    owner_d = owner_q;
    req_d = req_q;
    addr_pending_d = addr_pending_q;
    selected_owner = MemOwnerNone;
    selected_req = '0;
    selected_valid = 1'b0;
    selected_done = 1'b0;
    owner_done = 1'b0;
    mem_req_o = '0;
    ibus_resp_io.done = 1'b0;
    ibus_resp_io.data = '0;
    dbus_resp_io.done = 1'b0;
    dbus_resp_io.data_r = '0;

    // normal dataflow
    if (ibus_resp_io.valid) begin
      selected_owner = MemOwnerIbus;
      selected_req = get_ibus_req(ibus_resp_io.valid, ibus_resp_io.addr);
      selected_valid = 1'b1;
    end else if (dbus_resp_io.valid) begin
      selected_owner = MemOwnerDbus;
      selected_req = get_dbus_req(
        dbus_resp_io.valid,
        dbus_resp_io.addr,
        dbus_resp_io.size,
        dbus_resp_io.strobe,
        dbus_resp_io.data_w
      );
      selected_valid = 1'b1;
    end

    if (owner_q == MemOwnerNone) begin
      mem_req_o = selected_req;
      selected_done = selected_valid && mem_resp_o.addr_ok && mem_resp_o.data_ok;

      if (selected_valid && !selected_done) begin
        owner_d = selected_owner;
        req_d = selected_req;
        addr_pending_d = !mem_resp_o.addr_ok;
      end
    end else begin
      mem_req_o = req_q;
      mem_req_o.valid = addr_pending_q;
      owner_done = mem_resp_o.data_ok && (!addr_pending_q || mem_resp_o.addr_ok);

      if (addr_pending_q && mem_resp_o.addr_ok) begin
        addr_pending_d = 1'b0;
      end
      if (owner_done) begin
        owner_d = MemOwnerNone;
        req_d = '0;
        addr_pending_d = 1'b0;
      end
    end

    if (selected_done) begin
      if (selected_owner == MemOwnerIbus) begin
        ibus_resp_io.done = 1'b1;
        ibus_resp_io.data = mem_resp_o.data;
      end else if (selected_owner == MemOwnerDbus) begin
        dbus_resp_io.done = 1'b1;
        dbus_resp_io.data_r = mem_resp_o.data;
      end
    end

    if (owner_done) begin
      if (owner_q == MemOwnerIbus) begin
        ibus_resp_io.done = 1'b1;
        ibus_resp_io.data = mem_resp_o.data;
      end else if (owner_q == MemOwnerDbus) begin
        dbus_resp_io.done = 1'b1;
        dbus_resp_io.data_r = mem_resp_o.data;
      end
    end

    // control overwrite
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      owner_q <= MemOwnerNone;
      req_q <= '0;
      addr_pending_q <= 1'b0;
    end else begin
      owner_q <= owner_d;
      req_q <= req_d;
      addr_pending_q <= addr_pending_d;
    end
  end

  function automatic dbus_req_t get_ibus_req(
    input logic valid,
    input common::addr_t addr
  );
    return '{
      valid: valid,
      addr: addr,
      size: common::MSIZE8,
      strobe: '0,
      data: '0
    };
  endfunction

  function automatic dbus_req_t get_dbus_req(
    input logic valid,
    input common::addr_t addr,
    input common::msize_t size,
    input common::strobe_t strobe,
    input common::word_t data
  );
    return '{
      valid: valid,
      addr: addr,
      size: size,
      strobe: strobe,
      data: data
    };
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::file_log(
        "mem_adapter",
        $sformatf(
          "owner=%0d owner_d=%0d addr_pending=%0b ibus_valid=%0b dbus_valid=%0b mem_valid=%0b mem_addr=%016h addr_ok=%0b data_ok=%0b\n",
          owner_q,
          owner_d,
          addr_pending_q,
          ibus_resp_io.valid,
          dbus_resp_io.valid,
          mem_req_o.valid,
          mem_req_o.addr,
          mem_resp_o.addr_ok,
          mem_resp_o.data_ok
        )
      );
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "busy=%0b owner=%0d addr_pending=%0b ibus=%0b dbus=%0b mem=%0b addr_ok=%0b data_ok=%0b\n",
          owner_q != MemOwnerNone,
          owner_q,
          addr_pending_q,
          ibus_resp_io.valid,
          dbus_resp_io.valid,
          mem_req_o.valid,
          mem_resp_o.addr_ok,
          mem_resp_o.data_ok
        )
      );
    end
  end

endmodule

`endif
