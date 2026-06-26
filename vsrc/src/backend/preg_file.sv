`ifndef BACKEND_PREG_FILE_SV
`define BACKEND_PREG_FILE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

/**
 * Physical register file.
 *
 * Read responses are combinational from registered values.
 */
module preg_file
  import core_conf_pkg::ISSUE_WIDTH;
  import core_conf_pkg::PREG_SIZE;
(
    input logic clk,
    input logic rst,
    // read & write
    prf_read.resp read_i,
    prf_addr_read.resp addr_read_i,
    prf_write.receive write_i,
    // for issue queue insert
    output core_backend_pkg::preg_status_t status_o,
    // alloc & free
    prf_alloc.receive alloc_i,
    prf_free.receive free_i
);

  typedef struct packed {
    logic valid;
    common::word_t data;
  } preg_t;

  preg_t regs_d[PREG_SIZE];
  preg_t regs_q[PREG_SIZE];

  assign status_o = get_status(regs_q);

  always_comb begin : read_driver
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      read_i.data1[i] = regs_q[read_i.rs1[i]].data;
      read_i.data2[i] = regs_q[read_i.rs2[i]].data;
    end
    addr_read_i.data1 = regs_q[addr_read_i.rs1].data;
    addr_read_i.data2 = regs_q[addr_read_i.rs2].data;
  end : read_driver

  always_comb begin
    // default
    regs_d = regs_q;
    regs_d[0].valid = 1'b1;
    regs_d[0].data = '0;

    // normal dataflow
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < alloc_i.valid_cnt &&
          alloc_i.rd[i] != '0) begin
        regs_d[alloc_i.rd[i]].valid = 1'b0;
      end
    end

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < free_i.valid_cnt &&
          free_i.addr[i] != '0) begin
        regs_d[free_i.addr[i]].valid = 1'b0;
      end
    end

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (write_i.valid[i] && write_i.rd[i] != '0) begin
        regs_d[write_i.rd[i]] = '{valid: 1'b1, data: write_i.data[i]};
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      for (int i = 0; i < PREG_SIZE; i++) begin
        regs_q[i] <= '{valid: i < 32, data: '0};
      end
    end else begin
      regs_q <= regs_d;
    end
  end

  function automatic core_backend_pkg::preg_status_t get_status(input preg_t regs[PREG_SIZE]);
    core_backend_pkg::preg_status_t status;

    for (int i = 0; i < PREG_SIZE; i++) begin
      status[i] = regs[i].valid;
    end
    return status;
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "alloc_cnt=%0d free_cnt=%0d write0=%0b rr_rs1_0=%0d addr_rs1=%0d\n",
          alloc_i.valid_cnt,
          free_i.valid_cnt,
          write_i.valid[0],
          read_i.rs1[0],
          addr_read_i.rs1
        )
      );
      core_log_pkg::file_log(
        "preg_file",
        $sformatf(
          "alloc_cnt=%0d free_cnt=%0d write_valid0=%0b write_rd0=%0d rr_rs1_0=%0d rr_rs2_0=%0d addr_rs1=%0d addr_rs2=%0d\n",
          alloc_i.valid_cnt,
          free_i.valid_cnt,
          write_i.valid[0],
          write_i.rd[0],
          read_i.rs1[0],
          read_i.rs2[0],
          addr_read_i.rs1,
          addr_read_i.rs2
        )
      );
    end
  end

endmodule

`endif
