`ifndef BACKEND_PREG_FILE_SV
`define BACKEND_PREG_FILE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/interface.sv"

/**
 * Physical register file.
 *
 * Does not forward data from write ports to the read ports.
 */
module preg_file
  import core_conf_pkg::ISSUE_WIDTH;
  import core_conf_pkg::PREG_SIZE;
(
    input logic clk_i,
    input logic rst_i,
    output core_backend_pkg::preg_status_t status_o,
    prf_read.resp read_i[ISSUE_WIDTH],
    prf_read.resp addr_read_i,
    prf_alloc.receive alloc_i,
    prf_write.receive write_i[ISSUE_WIDTH],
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
      read_i[i].data1 = regs_q[read_i[i].rs1].data;
      read_i[i].data2 = regs_q[read_i[i].rs2].data;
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
      if (write_i[i].valid && write_i[i].rd != '0) begin
        regs_d[write_i[i].rd] = '{valid: 1'b1, data: write_i[i].data};
      end
    end
  end

  always_ff @(posedge clk_i) begin
    if (rst_i) begin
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

endmodule

`endif
