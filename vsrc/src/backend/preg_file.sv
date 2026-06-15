`ifndef BACKEND_PREG_FILE_SV
`define BACKEND_PREG_FILE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

module preg_file
  import core_conf_pkg::PREG_LOG_SIZE;
  import core_conf_pkg::PREG_SIZE;
  import core_backend_pkg::preg_status_t;
  import core_backend_pkg::preg_rreq_t;
  import core_backend_pkg::preg_rresp_t;
  import core_backend_pkg::preg_dst_t;
  import core_backend_pkg::preg_wreq_t;
  import core_backend_pkg::preg_freq_t;
(
    input logic clk_i,
    input logic rst_i,
    sig_com.src status_o,
    bi_com.resp read_i,
    bi_com.resp addr_read_i,
    uni_com.dst alloc_i,
    uni_com.dst write_i,
    uni_com.dst free_i
);

  /* Types */
  typedef struct packed {
    logic valid;
    common::word_t value;
  } preg_t;

  /* Physical Registers */
  preg_t var_regs[core_conf_pkg::PREG_SIZE - 2 : 0];
  preg_t regs[core_conf_pkg::PREG_SIZE - 1 : 0];
  preg_status_t status;
  preg_rreq_t rreq;
  preg_rreq_t addr_rreq;
  preg_rresp_t rresp;
  preg_rresp_t addr_rresp;
  preg_dst_t alloc;
  preg_wreq_t wreq;
  preg_freq_t freq;

  assign status_o.data = status;
  assign rreq = preg_rreq_t'(read_i.req_data);
  assign addr_rreq = preg_rreq_t'(addr_read_i.req_data);
  assign read_i.accept = 1'b1;
  assign read_i.done = 1'b1;
  assign read_i.resp_data = rresp;
  assign addr_read_i.accept = 1'b1;
  assign addr_read_i.done = 1'b1;
  assign addr_read_i.resp_data = addr_rresp;
  assign alloc = preg_dst_t'(alloc_i.data);
  assign wreq = preg_wreq_t'(write_i.data);
  assign freq = preg_freq_t'(free_i.data);
  assign alloc_i.consume = alloc_i.valid;
  assign write_i.consume = write_i.valid;
  assign free_i.consume = free_i.valid;

  function automatic common::word_t read_value_with_wb(input core_backend_pkg::preg_addr_t addr);
    if (write_i.valid && wreq.en && wreq.rd == addr) begin
      return wreq.data;
    end
    return regs[addr].value;
  endfunction

  always_comb begin : regs_driver
    regs[0] = '{valid: 1'b1, value: '0};
    for (int i = 1; i < PREG_SIZE; i++) regs[i] = var_regs[i-1];
  end

  /* Control Logic */
  always_comb begin : status_driver
    for (int i = 0; i < PREG_SIZE; i++) status[i].valid = regs[i].valid;
  end
  always_ff @(posedge clk_i) begin : action_driver
    if (rst_i) begin
      rresp <= '0;
      addr_rresp <= '0;
      for (int i = 1; i < PREG_SIZE; i++) begin
        var_regs[i-1].valid <= i < 32;
        var_regs[i-1].value <= '0;
      end
    end else begin
      // read request
      rresp.data1 <= read_value_with_wb(rreq.rs1);
      rresp.data2 <= read_value_with_wb(rreq.rs2);
      addr_rresp.data1 <= read_value_with_wb(addr_rreq.rs1);
      addr_rresp.data2 <= read_value_with_wb(addr_rreq.rs2);
      // allocation reserves the physical register for a future producer
      if (alloc_i.valid && alloc.wen && alloc.rd != '0) var_regs[alloc.rd-1].valid <= 1'b0;
      // write request
      if (write_i.valid && wreq.en && wreq.rd != '0)
        var_regs[wreq.rd-1] <= '{valid: 1'b1, value: wreq.data};
      // free request
      if (free_i.valid && freq.en && freq.addr != 0) var_regs[freq.addr-1].valid <= 1'b0;
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("preg_file", $sformatf(
                           "rst_i=%0b rreq_i.rs1=%0d rreq_i.rs2=%0d rresp_o.data1=%016h rresp_o.data2=%016h w_en=%0b w_rd=%0d w_data=%016h f_en=%0b f_addr=%0d\n",
                           rst_i,
                           rreq.rs1,
                           rreq.rs2,
                           rresp.data1,
                           rresp.data2,
                           write_i.valid && wreq.en,
                           wreq.rd,
                           wreq.data,
                           free_i.valid && freq.en,
                           freq.addr
                           ));
    for (int i = 0; i < PREG_SIZE; i++)
    core_log_pkg::file_log("preg_file", $sformatf(
                           "preg[%0d] valid=%0b value=%016h\n", i, regs[i].valid, regs[i].value));
  end

endmodule

`endif
