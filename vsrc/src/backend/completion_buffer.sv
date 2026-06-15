`ifndef BACKEND_COMPLETION_BUFFER_SV
`define BACKEND_COMPLETION_BUFFER_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

module completion_buffer
  import core_conf_pkg::COMPLETION_BUFFER_LOG_SIZE;
  import core_conf_pkg::COMPLETION_BUFFER_SIZE;
  import core_backend_pkg::completion_packet_t;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
(
    input logic clk_i,
    input logic rst_i,
    uni_com.dst pipeline_ctrl_i,
    uni_com.src alu_pipeline_ctrl_o[ALU_CNT - 1 : 0],
    uni_com.src mul_pipeline_ctrl_o[MUL_CNT - 1 : 0],
    uni_com.src div_pipeline_ctrl_o[DIV_CNT - 1 : 0],
    uni_com.src bru_pipeline_ctrl_o[BRU_CNT - 1 : 0],
    uni_com.src lsu_pipeline_ctrl_o[LSU_CNT - 1 : 0],
    // status
    sig_com.src full_o,
    // concurrent inputs
    uni_com.dst alu_completion_i[ALU_CNT - 1 : 0],
    uni_com.dst mul_completion_i[MUL_CNT - 1 : 0],
    uni_com.dst div_completion_i[DIV_CNT - 1 : 0],
    uni_com.dst bru_completion_i[BRU_CNT - 1 : 0],
    uni_com.dst lsu_completion_i[LSU_CNT - 1 : 0],
    // single output
    uni_com.src head_o
);

  localparam int COMPLETION_PORT_CNT = ALU_CNT + MUL_CNT + DIV_CNT + BRU_CNT + LSU_CNT;
  typedef logic [COMPLETION_BUFFER_LOG_SIZE : 0] completion_buffer_count_t;

  completion_packet_t alu_completion_packet[ALU_CNT - 1 : 0];
  completion_packet_t mul_completion_packet[MUL_CNT - 1 : 0];
  completion_packet_t div_completion_packet[DIV_CNT - 1 : 0];
  completion_packet_t bru_completion_packet[BRU_CNT - 1 : 0];
  completion_packet_t lsu_completion_packet[LSU_CNT - 1 : 0];
  logic alu_completion_valid[ALU_CNT - 1 : 0];
  logic mul_completion_valid[MUL_CNT - 1 : 0];
  logic div_completion_valid[DIV_CNT - 1 : 0];
  logic bru_completion_valid[BRU_CNT - 1 : 0];
  logic lsu_completion_valid[LSU_CNT - 1 : 0];
  logic completion_ack;
  completion_packet_t head;
  completion_packet_t entries[COMPLETION_BUFFER_SIZE - 1 : 0];
  completion_packet_t write_packet[COMPLETION_BUFFER_SIZE - 1 : 0];
  logic write_valid[COMPLETION_BUFFER_SIZE - 1 : 0];
  completion_buffer_count_t head_ptr, tail_ptr, count;
  completion_buffer_count_t push_count, pop_count;
  completion_buffer_count_t free_count;
  completion_buffer_count_t write_tail;
  completion_buffer_count_t ctrl_count;
  logic entry_valid[COMPLETION_BUFFER_SIZE - 1 : 0];
  logic [COMPLETION_BUFFER_LOG_SIZE - 1 : 0] entry_valid_idx;
  logic [COMPLETION_BUFFER_LOG_SIZE - 1 : 0] ctrl_entry_idx;
  completion_packet_t ctrl_entries[COMPLETION_BUFFER_SIZE - 1 : 0];
  core_backend_pkg::ctrl_t pipeline_ctrl;
  logic pipeline_ctrl_consumed;
  logic alu_pipeline_ctrl_consumed[ALU_CNT - 1 : 0];
  logic mul_pipeline_ctrl_consumed[MUL_CNT - 1 : 0];
  logic div_pipeline_ctrl_consumed[DIV_CNT - 1 : 0];
  logic bru_pipeline_ctrl_consumed[BRU_CNT - 1 : 0];
  logic lsu_pipeline_ctrl_consumed[LSU_CNT - 1 : 0];
  logic [63:0] push_cnt_q;
  logic [63:0] pop_cnt_q;
  logic [63:0] full_stall_cnt_q;

  assign head = head_o.valid ? entries[head_ptr[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] : '0;
  assign head_o.data = head;
  assign head_o.valid = count != '0;
  assign pop_count = completion_buffer_count_t'(head_o.valid && head_o.consume);
  assign free_count = COMPLETION_BUFFER_SIZE[COMPLETION_BUFFER_LOG_SIZE : 0] - count + pop_count;
  assign full_o.data = free_count < COMPLETION_PORT_CNT[COMPLETION_BUFFER_LOG_SIZE : 0];
  assign completion_ack = push_count <= free_count;
  assign pipeline_ctrl = core_backend_pkg::ctrl_t'(pipeline_ctrl_i.data);
  assign pipeline_ctrl_i.consume = pipeline_ctrl_i.valid && pipeline_ctrl_consumed;

  for (genvar i = 0; i < ALU_CNT; i++) begin : gen_alu_completion_com
    assign alu_completion_packet[i] = completion_packet_t'(alu_completion_i[i].data);
    assign alu_completion_valid[i] = alu_completion_i[i].valid;
    assign alu_completion_i[i].consume = alu_completion_i[i].valid && completion_ack;
    assign alu_pipeline_ctrl_o[i].valid = pipeline_ctrl_i.valid;
    assign alu_pipeline_ctrl_o[i].data = pipeline_ctrl;
    assign alu_pipeline_ctrl_consumed[i] = alu_pipeline_ctrl_o[i].consume;
  end
  for (genvar i = 0; i < MUL_CNT; i++) begin : gen_mul_completion_com
    assign mul_completion_packet[i] = completion_packet_t'(mul_completion_i[i].data);
    assign mul_completion_valid[i] = mul_completion_i[i].valid;
    assign mul_completion_i[i].consume = mul_completion_i[i].valid && completion_ack;
    assign mul_pipeline_ctrl_o[i].valid = pipeline_ctrl_i.valid;
    assign mul_pipeline_ctrl_o[i].data = pipeline_ctrl;
    assign mul_pipeline_ctrl_consumed[i] = mul_pipeline_ctrl_o[i].consume;
  end
  for (genvar i = 0; i < DIV_CNT; i++) begin : gen_div_completion_com
    assign div_completion_packet[i] = completion_packet_t'(div_completion_i[i].data);
    assign div_completion_valid[i] = div_completion_i[i].valid;
    assign div_completion_i[i].consume = div_completion_i[i].valid && completion_ack;
    assign div_pipeline_ctrl_o[i].valid = pipeline_ctrl_i.valid;
    assign div_pipeline_ctrl_o[i].data = pipeline_ctrl;
    assign div_pipeline_ctrl_consumed[i] = div_pipeline_ctrl_o[i].consume;
  end
  for (genvar i = 0; i < BRU_CNT; i++) begin : gen_bru_completion_com
    assign bru_completion_packet[i] = completion_packet_t'(bru_completion_i[i].data);
    assign bru_completion_valid[i] = bru_completion_i[i].valid;
    assign bru_completion_i[i].consume = bru_completion_i[i].valid && completion_ack;
    assign bru_pipeline_ctrl_o[i].valid = pipeline_ctrl_i.valid;
    assign bru_pipeline_ctrl_o[i].data = pipeline_ctrl;
    assign bru_pipeline_ctrl_consumed[i] = bru_pipeline_ctrl_o[i].consume;
  end
  for (genvar i = 0; i < LSU_CNT; i++) begin : gen_lsu_completion_com
    assign lsu_completion_packet[i] = completion_packet_t'(lsu_completion_i[i].data);
    assign lsu_completion_valid[i] = lsu_completion_i[i].valid;
    assign lsu_completion_i[i].consume = lsu_completion_i[i].valid && completion_ack;
    assign lsu_pipeline_ctrl_o[i].valid = pipeline_ctrl_i.valid;
    assign lsu_pipeline_ctrl_o[i].data = pipeline_ctrl;
    assign lsu_pipeline_ctrl_consumed[i] = lsu_pipeline_ctrl_o[i].consume;
  end

  always_comb begin : pipeline_ctrl_consume_driver
    pipeline_ctrl_consumed = 1'b1;
    for (int i = 0; i < ALU_CNT; i++) pipeline_ctrl_consumed &= alu_pipeline_ctrl_consumed[i];
    for (int i = 0; i < MUL_CNT; i++) pipeline_ctrl_consumed &= mul_pipeline_ctrl_consumed[i];
    for (int i = 0; i < DIV_CNT; i++) pipeline_ctrl_consumed &= div_pipeline_ctrl_consumed[i];
    for (int i = 0; i < BRU_CNT; i++) pipeline_ctrl_consumed &= bru_pipeline_ctrl_consumed[i];
    for (int i = 0; i < LSU_CNT; i++) pipeline_ctrl_consumed &= lsu_pipeline_ctrl_consumed[i];
  end

  always_comb begin : push_count_driver
    push_count = '0;
    for (int i = 0; i < ALU_CNT; i++)
    push_count += completion_buffer_count_t'(alu_completion_valid[i]);
    for (int i = 0; i < MUL_CNT; i++)
    push_count += completion_buffer_count_t'(mul_completion_valid[i]);
    for (int i = 0; i < DIV_CNT; i++)
    push_count += completion_buffer_count_t'(div_completion_valid[i]);
    for (int i = 0; i < BRU_CNT; i++)
    push_count += completion_buffer_count_t'(bru_completion_valid[i]);
    for (int i = 0; i < LSU_CNT; i++)
    push_count += completion_buffer_count_t'(lsu_completion_valid[i]);
  end

  always_comb begin : write_driver
    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) begin
      write_valid[i]  = 1'b0;
      write_packet[i] = '0;
    end
    write_tail = tail_ptr;
    if (push_count <= free_count) begin
      for (int i = 0; i < ALU_CNT; i++) begin
        if (alu_completion_valid[i]) begin
          write_valid[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = 1'b1;
          write_packet[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = alu_completion_packet[i];
          write_tail = write_tail + 1;
        end
      end
      for (int i = 0; i < MUL_CNT; i++) begin
        if (mul_completion_valid[i]) begin
          write_valid[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = 1'b1;
          write_packet[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = mul_completion_packet[i];
          write_tail = write_tail + 1;
        end
      end
      for (int i = 0; i < DIV_CNT; i++) begin
        if (div_completion_valid[i]) begin
          write_valid[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = 1'b1;
          write_packet[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = div_completion_packet[i];
          write_tail = write_tail + 1;
        end
      end
      for (int i = 0; i < BRU_CNT; i++) begin
        if (bru_completion_valid[i]) begin
          write_valid[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = 1'b1;
          write_packet[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = bru_completion_packet[i];
          write_tail = write_tail + 1;
        end
      end
      for (int i = 0; i < LSU_CNT; i++) begin
        if (lsu_completion_valid[i]) begin
          write_valid[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = 1'b1;
          write_packet[write_tail[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = lsu_completion_packet[i];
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

  always_comb begin : ctrl_entry_driver
    ctrl_count = '0;
    ctrl_entry_idx = '0;
    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) ctrl_entries[i] = '0;

    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) begin
      if (completion_buffer_count_t'(i) < count) begin
        ctrl_entry_idx = head_ptr[COMPLETION_BUFFER_LOG_SIZE - 1 : 0] +
        COMPLETION_BUFFER_LOG_SIZE'(i);
        if (!(pipeline_ctrl_i.valid &&
              core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, entries[ctrl_entry_idx].instr_mask))) begin
          ctrl_entries[ctrl_count[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = entries[ctrl_entry_idx];
          ctrl_entries[ctrl_count[COMPLETION_BUFFER_LOG_SIZE-1 : 0]].instr_mask =
              pipeline_ctrl_i.valid ?
              core_backend_pkg::ctrl_apply_mask(pipeline_ctrl, entries[ctrl_entry_idx].instr_mask) :
              entries[ctrl_entry_idx].instr_mask;
          ctrl_count = ctrl_count + 1'b1;
        end
      end
    end

    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) begin
      if (write_valid[i]) begin
        if (!(pipeline_ctrl_i.valid &&
              core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, write_packet[i].instr_mask))) begin
          ctrl_entries[ctrl_count[COMPLETION_BUFFER_LOG_SIZE-1 : 0]] = write_packet[i];
          ctrl_entries[ctrl_count[COMPLETION_BUFFER_LOG_SIZE-1 : 0]].instr_mask =
              pipeline_ctrl_i.valid ?
              core_backend_pkg::ctrl_apply_mask(pipeline_ctrl, write_packet[i].instr_mask) :
              write_packet[i].instr_mask;
          ctrl_count = ctrl_count + 1'b1;
        end
      end
    end
  end

  always_ff @(posedge clk_i) begin : completion_buffer_driver
    if (rst_i) begin
      head_ptr <= '0;
      tail_ptr <= '0;
      count <= '0;
      push_cnt_q <= '0;
      pop_cnt_q <= '0;
      full_stall_cnt_q <= '0;
    end else begin
      if (pipeline_ctrl_i.valid) begin
        for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) entries[i] <= ctrl_entries[i];
        head_ptr <= '0;
        tail_ptr <= ctrl_count;
        count <= ctrl_count;
        push_cnt_q <= push_cnt_q + 64'(push_count);
        pop_cnt_q <= pop_cnt_q + 64'(pop_count);
      end else begin
        if (push_count > free_count) begin
          full_stall_cnt_q <= full_stall_cnt_q + 64'd1;
        $error("Trying to register completions into a full_o completion buffer.");
        end

        for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++)
        if (write_valid[i]) entries[i] <= write_packet[i];

        head_ptr <= head_ptr + pop_count;
        tail_ptr <= tail_ptr + push_count;
        count <= count + push_count - pop_count;
        push_cnt_q <= push_cnt_q + 64'(push_count);
        pop_cnt_q <= pop_cnt_q + 64'(pop_count);
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("completion_buffer", $sformatf(
                           "rst=%0b full=%0b head_valid=%0b head_ack=%0b head_ptr=%0d tail_ptr=%0d count=%0d push=%0d pop=%0d free=%0d ctrl_valid=%0b ctrl_consume=%0b ctrl_type=%0d ctrl_mask=%0h ctrl_count=%0d\n",
                           rst_i,
                           full_o.data,
                           head_o.valid,
                           head_o.consume,
                           head_ptr,
                           tail_ptr,
                           count,
                           push_count,
                           pop_count,
                           free_count,
                           pipeline_ctrl_i.valid,
                           pipeline_ctrl_i.consume,
                           pipeline_ctrl.ctrl_type,
                           pipeline_ctrl.spec_mask,
                           ctrl_count
                           ));
    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++)
    core_log_pkg::file_log("completion_buffer", $sformatf(
                           "entry[%0d] valid=%0b dst_wen=%0b dst=%0d data=%016h rob=%0d instr_mask=%0h write_valid=%0b write_dst_wen=%0b write_dst=%0d write_data=%016h write_rob=%0d write_mask=%0h ctrl_keep=%0b\n",
                           i,
                           entry_valid[i],
                           entries[i].dst_reg.wen,
                           entries[i].dst_reg.rd,
                           entries[i].dst_data,
                           entries[i].reorder_buffer_idx,
                           entries[i].instr_mask,
                           write_valid[i],
                           write_packet[i].dst_reg.wen,
                           write_packet[i].dst_reg.rd,
                           write_packet[i].dst_data,
                           write_packet[i].reorder_buffer_idx,
                           write_packet[i].instr_mask,
                           !(
                               pipeline_ctrl_i.valid &&
                               core_backend_pkg::ctrl_flush_packet(
                                   pipeline_ctrl, entries[i].instr_mask
                               )
                           )
                           ));
    core_log_pkg::perf_log("completion_buffer", $sformatf(
                           "push=%0d pop=%0d full_stall=%0d count=%0d full=%0b head_valid=%0b head_consume=%0b push_now=%0d pop_now=%0d ctrl_valid=%0b\n",
                           push_cnt_q,
                           pop_cnt_q,
                           full_stall_cnt_q,
                           count,
                           full_o.data,
                           head_o.valid,
                           head_o.consume,
                           push_count,
                           pop_count,
                           pipeline_ctrl_i.valid
                           ));
  end

endmodule

`endif
