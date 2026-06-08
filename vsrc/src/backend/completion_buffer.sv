`ifndef BACKEND_COMPLETION_BUFFER_SV
`define BACKEND_COMPLETION_BUFFER_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module completion_buffer
  import core_conf_pkg::COMPLETION_BUFFER_LOG_SIZE;
  import core_conf_pkg::COMPLETION_BUFFER_SIZE;
  import core_backend_pkg::completion_packet_t;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::LSU_CNT;
(
    input logic clk_i,
    input logic rst_i,
    // status
    output logic full_o,
    // concurrent inputs
    input completion_packet_t alu_completion_packets_i[ALU_CNT - 1 : 0],
    input logic alu_completion_valid_i[ALU_CNT - 1 : 0],
    output logic alu_completion_ack_o[ALU_CNT - 1 : 0],
    input completion_packet_t mul_completion_packets_i[MUL_CNT - 1 : 0],
    input logic mul_completion_valid_i[MUL_CNT - 1 : 0],
    output logic mul_completion_ack_o[MUL_CNT - 1 : 0],
    input completion_packet_t div_completion_packets_i[DIV_CNT - 1 : 0],
    input logic div_completion_valid_i[DIV_CNT - 1 : 0],
    output logic div_completion_ack_o[DIV_CNT - 1 : 0],
    input completion_packet_t lsu_completion_packets_i[LSU_CNT - 1 : 0],
    input logic lsu_completion_valid_i[LSU_CNT - 1 : 0],
    output logic lsu_completion_ack_o[LSU_CNT - 1 : 0],
    // single output
    output completion_packet_t head_o,
    output logic head_valid_o,
    input logic head_ack_i
);

  localparam int COMPLETION_PORT_CNT = ALU_CNT + MUL_CNT + DIV_CNT + LSU_CNT;
  typedef logic [COMPLETION_BUFFER_LOG_SIZE : 0] completion_buffer_count_t;

  completion_packet_t entries[COMPLETION_BUFFER_SIZE - 1 : 0];
  completion_packet_t write_packet[COMPLETION_BUFFER_SIZE - 1 : 0];
  logic write_valid[COMPLETION_BUFFER_SIZE - 1 : 0];
  completion_buffer_count_t head_ptr, tail_ptr, count;
  completion_buffer_count_t push_count, pop_count;
  completion_buffer_count_t free_count;
  completion_buffer_count_t write_tail;
  logic entry_valid[COMPLETION_BUFFER_SIZE - 1 : 0];
  logic [COMPLETION_BUFFER_LOG_SIZE - 1 : 0] entry_valid_idx;

  assign head_o = head_valid_o ? entries[head_ptr[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] : '0;
  assign head_valid_o = count != '0;
  assign pop_count = completion_buffer_count_t'(head_valid_o && head_ack_i);
  assign free_count = COMPLETION_BUFFER_SIZE[COMPLETION_BUFFER_LOG_SIZE : 0] - count + pop_count;
  assign full_o = free_count < COMPLETION_PORT_CNT[COMPLETION_BUFFER_LOG_SIZE : 0];

  always_comb begin : push_count_driver
    push_count = '0;
    for (int i = 0; i < ALU_CNT; i++)
    push_count += completion_buffer_count_t'(alu_completion_valid_i[i]);
    for (int i = 0; i < MUL_CNT; i++)
    push_count += completion_buffer_count_t'(mul_completion_valid_i[i]);
    for (int i = 0; i < DIV_CNT; i++)
    push_count += completion_buffer_count_t'(div_completion_valid_i[i]);
    for (int i = 0; i < LSU_CNT; i++)
    push_count += completion_buffer_count_t'(lsu_completion_valid_i[i]);
  end

  always_comb begin : write_driver
    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) begin
      write_valid[i]  = 1'b0;
      write_packet[i] = '0;
    end
    for (int i = 0; i < ALU_CNT; i++) alu_completion_ack_o[i] = push_count <= free_count;
    for (int i = 0; i < MUL_CNT; i++) mul_completion_ack_o[i] = push_count <= free_count;
    for (int i = 0; i < DIV_CNT; i++) div_completion_ack_o[i] = push_count <= free_count;
    for (int i = 0; i < LSU_CNT; i++) lsu_completion_ack_o[i] = push_count <= free_count;

    write_tail = tail_ptr;
    if (push_count <= free_count) begin
      for (int i = 0; i < ALU_CNT; i++) begin
        if (alu_completion_valid_i[i]) begin
          write_valid[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = 1'b1;
          write_packet[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = alu_completion_packets_i[i];
          write_tail = write_tail + 1;
        end
      end
      for (int i = 0; i < MUL_CNT; i++) begin
        if (mul_completion_valid_i[i]) begin
          write_valid[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = 1'b1;
          write_packet[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = mul_completion_packets_i[i];
          write_tail = write_tail + 1;
        end
      end
      for (int i = 0; i < DIV_CNT; i++) begin
        if (div_completion_valid_i[i]) begin
          write_valid[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = 1'b1;
          write_packet[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = div_completion_packets_i[i];
          write_tail = write_tail + 1;
        end
      end
      for (int i = 0; i < LSU_CNT; i++) begin
        if (lsu_completion_valid_i[i]) begin
          write_valid[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = 1'b1;
          write_packet[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = lsu_completion_packets_i[i];
          write_tail = write_tail + 1;
        end
      end
    end
  end

  always_comb begin : entry_valid_driver
    entry_valid_idx = '0;
    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) entry_valid[i] = 1'b0;
    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) begin
      if (completion_buffer_count_t'(i) < count) begin
        entry_valid_idx = head_ptr[COMPLETION_BUFFER_LOG_SIZE - 1 : 0] +
        COMPLETION_BUFFER_LOG_SIZE'(i);
        entry_valid[entry_valid_idx] = 1'b1;
      end
    end
  end

  always_ff @(posedge clk_i) begin : completion_buffer_driver
    if (rst_i) begin
      head_ptr <= '0;
      tail_ptr <= '0;
      count <= '0;
    end else begin
      if (push_count > free_count)
        $error("Trying to register completions into a full_o completion buffer.");

      for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++)
      if (write_valid[i]) entries[i] <= write_packet[i];

      head_ptr <= head_ptr + pop_count;
      tail_ptr <= tail_ptr + push_count;
      count <= count + push_count - pop_count;
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("completion_buffer", $sformatf(
                           "rst_i=%0b full_o=%0b head_valid_o=%0b head_ack_i=%0b head_ptr=%0d tail_ptr=%0d count=%0d push=%0d pop=%0d free=%0d\n",
                           rst_i,
                           full_o,
                           head_valid_o,
                           head_ack_i,
                           head_ptr,
                           tail_ptr,
                           count,
                           push_count,
                           pop_count,
                           free_count
                           ));
    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++)
    core_log_pkg::file_log("completion_buffer", $sformatf(
                           "entry[%0d] valid=%0b dst_wen=%0b dst=%0d data=%016h rob=%0d write_valid=%0b write_dst_wen=%0b write_dst=%0d write_data=%016h write_rob=%0d\n",
                           i,
                           entry_valid[i],
                           entries[i].dst_reg.wen,
                           entries[i].dst_reg.rd,
                           entries[i].dst_data,
                           entries[i].reorder_buffer_idx,
                           write_valid[i],
                           write_packet[i].dst_reg.wen,
                           write_packet[i].dst_reg.rd,
                           write_packet[i].dst_data,
                           write_packet[i].reorder_buffer_idx
                           ));
  end

endmodule

`endif
