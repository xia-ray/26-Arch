`ifndef FRONTEND_FUSION_QUEUE_SV
`define FRONTEND_FUSION_QUEUE_SV

`ifdef VERILATOR
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/frontend/interface.sv"
`include "src/interface.sv"
`endif

module fusion_queue
  import core_conf_pkg::FUSION_QUEUE_LOG_SIZE;
  import core_conf_pkg::FUSION_QUEUE_SIZE;
  import core_conf_pkg::ISSUE_WIDTH;
  import core_frontend_pkg::decode_packet_t;
  import core_common_pkg::instr_packet_t;
(
    input logic clk, rst,
    id_fusion_reg.dst id_fusion_reg_dst_i,
    frontend_backend_reg.src frontend_backend_reg_src
);

  typedef core_common_pkg::issue_size_t issue_cnt_t;
  typedef logic[FUSION_QUEUE_LOG_SIZE - 1 : 0] queue_idx_t;
  typedef logic[FUSION_QUEUE_LOG_SIZE : 0] queue_cnt_t;
  typedef instr_packet_t instr_packet_batch_t[ISSUE_WIDTH];

  instr_packet_t buffer_d[FUSION_QUEUE_SIZE], buffer_q[FUSION_QUEUE_SIZE];
  queue_idx_t head_idx_d, head_idx_q;
  queue_idx_t tail_idx_d, tail_idx_q;
  queue_cnt_t count_d, count_q;

`ifndef SYNTHESIS
  longint unsigned perf_occupancy_cycles;
`endif

  assign id_fusion_reg_dst_i.flush = frontend_backend_reg_src.flush;
  assign id_fusion_reg_dst_i.flush_info = frontend_backend_reg_src.flush_info;
  assign id_fusion_reg_dst_i.consume_cnt = get_input_consume_cnt(
      id_fusion_reg_dst_i.valid_cnt,
      count_q,
      frontend_backend_reg_src.consume_cnt,
      frontend_backend_reg_src.flush
  );

  assign frontend_backend_reg_src.valid_cnt = get_output_cnt(count_q);
  assign frontend_backend_reg_src.instr_packet = get_output_packet(
      buffer_q,
      head_idx_q,
      count_q
  );

  /* Combination Block for the Register Values Next Cycle */
  always_comb begin
    issue_cnt_t pop_cnt;
    issue_cnt_t push_cnt;

    buffer_d = buffer_q;
    head_idx_d = head_idx_q;
    tail_idx_d = tail_idx_q;
    count_d = count_q;

    pop_cnt = get_output_consume_cnt(frontend_backend_reg_src.consume_cnt, count_q);
    push_cnt = get_input_insert_cnt(
        id_fusion_reg_dst_i.valid_cnt,
        count_q,
        frontend_backend_reg_src.consume_cnt,
        frontend_backend_reg_src.flush
    );

    head_idx_d = get_next_idx(head_idx_q, pop_cnt);
    count_d = count_q - queue_cnt_t'(pop_cnt);

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (i < int'(push_cnt)) begin
        buffer_d[get_wr_idx(tail_idx_q, i)] =
            instr_packet_t'(id_fusion_reg_dst_i.decode_packet[i]);
      end
    end

    tail_idx_d = get_next_idx(tail_idx_q, push_cnt);
    count_d = count_d + queue_cnt_t'(push_cnt);

    if (frontend_backend_reg_src.flush) begin
      head_idx_d = '0;
      tail_idx_d = '0;
      count_d = '0;
      for (int i = 0; i < FUSION_QUEUE_SIZE; i++) begin
        buffer_d[i] = '0;
      end
    end
  end

  /* FF Block to Drive the Register */
  always_ff @(posedge clk) begin
    if (rst) begin
      head_idx_q <= '0;
      tail_idx_q <= '0;
      count_q <= '0;
      for (int i = 0; i < FUSION_QUEUE_SIZE; i++) begin
        buffer_q[i] <= '0;
      end
    end else begin
      head_idx_q <= head_idx_d;
      tail_idx_q <= tail_idx_d;
      count_q <= count_d;
      for (int i = 0; i < FUSION_QUEUE_SIZE; i++) begin
        buffer_q[i] <= buffer_d[i];
      end
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_occupancy_cycles <= '0;
    end else begin
      perf_occupancy_cycles <= perf_occupancy_cycles + longint'(count_q);
    end
  end
`endif

  /* Function */
  function automatic issue_cnt_t get_input_consume_cnt(
    input issue_cnt_t valid_cnt,
    input queue_cnt_t count,
    input issue_cnt_t output_consume_cnt,
    input logic flush
  );
    if (flush) return '0;
    return get_input_insert_cnt(valid_cnt, count, output_consume_cnt, flush);
  endfunction

  function automatic issue_cnt_t get_input_insert_cnt(
    input issue_cnt_t valid_cnt,
    input queue_cnt_t count,
    input issue_cnt_t output_consume_cnt,
    input logic flush
  );
    queue_cnt_t free_cnt;
    if (flush) return '0;
    free_cnt = queue_cnt_t'(FUSION_QUEUE_SIZE) -
               (count - queue_cnt_t'(get_output_consume_cnt(
                   output_consume_cnt,
                   count
               )));
    return min_issue_cnt(valid_cnt, queue_cnt_to_issue_cnt(free_cnt));
  endfunction

  function automatic issue_cnt_t get_output_consume_cnt(
    input issue_cnt_t consume_cnt,
    input queue_cnt_t count
  );
    return min_issue_cnt(consume_cnt, get_output_cnt(count));
  endfunction

  function automatic instr_packet_batch_t get_output_packet(
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    instr_packet_batch_t instr_packet;
    issue_cnt_t output_cnt;
    output_cnt = get_output_cnt(count);
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      instr_packet[i] = i < int'(output_cnt) ? buffer[get_rd_idx(head_idx, i)] : '0;
    end
    return instr_packet;
  endfunction

  function automatic issue_cnt_t get_output_cnt(input queue_cnt_t count);
    return queue_cnt_to_issue_cnt(count);
  endfunction

  function automatic issue_cnt_t queue_cnt_to_issue_cnt(input queue_cnt_t count);
    return count > queue_cnt_t'(ISSUE_WIDTH) ? issue_cnt_t'(ISSUE_WIDTH) :
                                               issue_cnt_t'(count);
  endfunction

  function automatic issue_cnt_t min_issue_cnt(
    input issue_cnt_t lhs,
    input issue_cnt_t rhs
  );
    return lhs < rhs ? lhs : rhs;
  endfunction

  function automatic queue_idx_t get_next_idx(
    input queue_idx_t idx,
    input issue_cnt_t offset
  );
    return idx + queue_idx_t'(offset);
  endfunction

  function automatic queue_idx_t get_rd_idx(
    input queue_idx_t head_idx,
    input int offset
  );
    return head_idx + queue_idx_t'(offset);
  endfunction

  function automatic queue_idx_t get_wr_idx(
    input queue_idx_t tail_idx,
    input int offset
  );
    return tail_idx + queue_idx_t'(offset);
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "occupancy=%0d curr_occupancy=%0d in_cnt=%0d out_cnt=%0d out_consume=%0d flush=%0b\n",
`ifndef SYNTHESIS
          perf_occupancy_cycles,
`else
          0,
`endif
          count_q,
          id_fusion_reg_dst_i.valid_cnt,
          frontend_backend_reg_src.valid_cnt,
          frontend_backend_reg_src.consume_cnt,
          frontend_backend_reg_src.flush
        )
      );
      core_log_pkg::file_log(
        "fusion_queue",
        $sformatf(
          "count=%0d count_d=%0d head=%0d tail=%0d in_valid_cnt=%0d in_consume=%0d out_valid_cnt=%0d out_consume=%0d flush=%0b\n",
          count_q,
          count_d,
          head_idx_q,
          tail_idx_q,
          id_fusion_reg_dst_i.valid_cnt,
          id_fusion_reg_dst_i.consume_cnt,
          frontend_backend_reg_src.valid_cnt,
          frontend_backend_reg_src.consume_cnt,
          frontend_backend_reg_src.flush
        )
      );
    end
  end
endmodule

`endif
