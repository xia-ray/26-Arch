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
  import core_conf_pkg::FUSION_ADDI_LOAD_ENABLE;
  import core_conf_pkg::FUSION_AUIPC_ADDI_ENABLE;
  import core_conf_pkg::FUSION_AUIPC_ADDIW_ENABLE;
  import core_conf_pkg::FUSION_AUIPC_JALR_ENABLE;
  import core_conf_pkg::FUSION_AUIPC_LOAD_ENABLE;
  import core_conf_pkg::FUSION_QUEUE_LOG_SIZE;
  import core_conf_pkg::FUSION_QUEUE_SIZE;
  import core_conf_pkg::FUSION_LUI_ADDI_ENABLE;
  import core_conf_pkg::FUSION_LUI_ADDIW_ENABLE;
  import core_conf_pkg::FUSION_LUI_JALR_ENABLE;
  import core_conf_pkg::FUSION_LUI_LOAD_ENABLE;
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

  localparam logic[6:0] OPCODE_OP_IMM = 7'b0010011;
  localparam logic[6:0] OPCODE_OP_IMM_32 = 7'b0011011;
  localparam logic[6:0] OPCODE_LOAD   = 7'b0000011;
  localparam logic[6:0] OPCODE_JALR   = 7'b1100111;
  localparam logic[6:0] OPCODE_AUIPC  = 7'b0010111;
  localparam logic[6:0] OPCODE_LUI    = 7'b0110111;

  typedef enum logic[3:0] {
    FUSE_NONE,
    FUSE_LUI_ADDI,
    FUSE_AUIPC_ADDI,
    FUSE_LUI_ADDIW,
    FUSE_AUIPC_ADDIW,
    FUSE_LUI_LOAD,
    FUSE_AUIPC_LOAD,
    FUSE_ADDI_LOAD,
    FUSE_LUI_JALR,
    FUSE_AUIPC_JALR
  } fuse_type_e;

  instr_packet_t buffer_d[FUSION_QUEUE_SIZE], buffer_q[FUSION_QUEUE_SIZE];
  queue_idx_t head_idx_d, head_idx_q;
  queue_idx_t tail_idx_d, tail_idx_q;
  queue_cnt_t count_d, count_q;
  issue_cnt_t fusion_lui_addi_cnt;
  issue_cnt_t fusion_auipc_addi_cnt;
  issue_cnt_t fusion_lui_addiw_cnt;
  issue_cnt_t fusion_auipc_addiw_cnt;
  issue_cnt_t fusion_lui_load_cnt;
  issue_cnt_t fusion_auipc_load_cnt;
  issue_cnt_t fusion_addi_load_cnt;
  issue_cnt_t fusion_lui_jalr_cnt;
  issue_cnt_t fusion_auipc_jalr_cnt;

`ifndef SYNTHESIS
  longint unsigned perf_occupancy_cycles;
  longint unsigned perf_lui_addi_fusions;
  longint unsigned perf_auipc_addi_fusions;
  longint unsigned perf_lui_addiw_fusions;
  longint unsigned perf_auipc_addiw_fusions;
  longint unsigned perf_lui_load_fusions;
  longint unsigned perf_auipc_load_fusions;
  longint unsigned perf_addi_load_fusions;
  longint unsigned perf_lui_jalr_fusions;
  longint unsigned perf_auipc_jalr_fusions;
`endif

  assign id_fusion_reg_dst_i.flush = frontend_backend_reg_src.flush;
  assign id_fusion_reg_dst_i.flush_info = frontend_backend_reg_src.flush_info;
  assign id_fusion_reg_dst_i.consume_cnt = get_input_consume_cnt(
      id_fusion_reg_dst_i.valid_cnt,
      buffer_q,
      head_idx_q,
      count_q,
      frontend_backend_reg_src.consume_cnt,
      frontend_backend_reg_src.flush
  );

  assign frontend_backend_reg_src.valid_cnt = get_output_cnt(buffer_q, head_idx_q, count_q);
  assign frontend_backend_reg_src.instr_packet = get_output_packet(
      buffer_q,
      head_idx_q,
      count_q
  );

  /* Combination Block for the Register Values Next Cycle */
  always_comb begin
    issue_cnt_t pop_cnt;
    issue_cnt_t push_cnt;
    instr_packet_t input_packet[ISSUE_WIDTH];

    buffer_d = buffer_q;
    head_idx_d = head_idx_q;
    tail_idx_d = tail_idx_q;
    count_d = count_q;
    fusion_lui_addi_cnt = '0;
    fusion_auipc_addi_cnt = '0;
    fusion_lui_addiw_cnt = '0;
    fusion_auipc_addiw_cnt = '0;
    fusion_lui_load_cnt = '0;
    fusion_auipc_load_cnt = '0;
    fusion_addi_load_cnt = '0;
    fusion_lui_jalr_cnt = '0;
    fusion_auipc_jalr_cnt = '0;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      input_packet[i] = make_input_packet(id_fusion_reg_dst_i.decode_packet[i]);
    end

    pop_cnt = get_output_raw_consume_cnt(
        frontend_backend_reg_src.consume_cnt,
        buffer_q,
        head_idx_q,
        count_q
    );
    push_cnt = get_input_insert_cnt(
        id_fusion_reg_dst_i.valid_cnt,
        buffer_q,
        head_idx_q,
        count_q,
        frontend_backend_reg_src.consume_cnt,
        frontend_backend_reg_src.flush
    );
    fusion_lui_addi_cnt = get_consumed_lui_addi_cnt(
        frontend_backend_reg_src.consume_cnt,
        buffer_q,
        head_idx_q,
        count_q
    );
    fusion_auipc_addi_cnt = get_consumed_auipc_addi_cnt(
        frontend_backend_reg_src.consume_cnt,
        buffer_q,
        head_idx_q,
        count_q
    );
    fusion_lui_addiw_cnt = get_consumed_lui_addiw_cnt(
        frontend_backend_reg_src.consume_cnt,
        buffer_q,
        head_idx_q,
        count_q
    );
    fusion_auipc_addiw_cnt = get_consumed_auipc_addiw_cnt(
        frontend_backend_reg_src.consume_cnt,
        buffer_q,
        head_idx_q,
        count_q
    );
    fusion_lui_load_cnt = get_consumed_lui_load_cnt(
        frontend_backend_reg_src.consume_cnt,
        buffer_q,
        head_idx_q,
        count_q
    );
    fusion_auipc_load_cnt = get_consumed_auipc_load_cnt(
        frontend_backend_reg_src.consume_cnt,
        buffer_q,
        head_idx_q,
        count_q
    );
    fusion_addi_load_cnt = get_consumed_addi_load_cnt(
        frontend_backend_reg_src.consume_cnt,
        buffer_q,
        head_idx_q,
        count_q
    );
    fusion_lui_jalr_cnt = get_consumed_lui_jalr_cnt(
        frontend_backend_reg_src.consume_cnt,
        buffer_q,
        head_idx_q,
        count_q
    );
    fusion_auipc_jalr_cnt = get_consumed_auipc_jalr_cnt(
        frontend_backend_reg_src.consume_cnt,
        buffer_q,
        head_idx_q,
        count_q
    );

    head_idx_d = get_next_idx(head_idx_q, pop_cnt);
    count_d = count_q - queue_cnt_t'(pop_cnt);

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (i < int'(push_cnt)) begin
        buffer_d[get_wr_idx(tail_idx_q, i)] = input_packet[i];
      end
    end

    tail_idx_d = get_next_idx(tail_idx_q, push_cnt);
    count_d = count_d + queue_cnt_t'(push_cnt);

    if (frontend_backend_reg_src.flush) begin
      head_idx_d = '0;
      tail_idx_d = '0;
      count_d = '0;
      fusion_lui_addi_cnt = '0;
      fusion_auipc_addi_cnt = '0;
      fusion_lui_addiw_cnt = '0;
      fusion_auipc_addiw_cnt = '0;
      fusion_lui_load_cnt = '0;
      fusion_auipc_load_cnt = '0;
      fusion_addi_load_cnt = '0;
      fusion_lui_jalr_cnt = '0;
      fusion_auipc_jalr_cnt = '0;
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
      perf_lui_addi_fusions <= '0;
      perf_auipc_addi_fusions <= '0;
      perf_lui_addiw_fusions <= '0;
      perf_auipc_addiw_fusions <= '0;
      perf_lui_load_fusions <= '0;
      perf_auipc_load_fusions <= '0;
      perf_addi_load_fusions <= '0;
      perf_lui_jalr_fusions <= '0;
      perf_auipc_jalr_fusions <= '0;
    end else begin
      perf_occupancy_cycles <= perf_occupancy_cycles + longint'(count_q);
      perf_lui_addi_fusions <= perf_lui_addi_fusions +
                                longint'(fusion_lui_addi_cnt);
      perf_auipc_addi_fusions <= perf_auipc_addi_fusions +
                                  longint'(fusion_auipc_addi_cnt);
      perf_lui_addiw_fusions <= perf_lui_addiw_fusions +
                                 longint'(fusion_lui_addiw_cnt);
      perf_auipc_addiw_fusions <= perf_auipc_addiw_fusions +
                                   longint'(fusion_auipc_addiw_cnt);
      perf_lui_load_fusions <= perf_lui_load_fusions +
                                longint'(fusion_lui_load_cnt);
      perf_auipc_load_fusions <= perf_auipc_load_fusions +
                                  longint'(fusion_auipc_load_cnt);
      perf_addi_load_fusions <= perf_addi_load_fusions +
                                 longint'(fusion_addi_load_cnt);
      perf_lui_jalr_fusions <= perf_lui_jalr_fusions +
                                longint'(fusion_lui_jalr_cnt);
      perf_auipc_jalr_fusions <= perf_auipc_jalr_fusions +
                                  longint'(fusion_auipc_jalr_cnt);
    end
  end
`endif

  /* Function */
  function automatic issue_cnt_t get_input_consume_cnt(
    input issue_cnt_t valid_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count,
    input issue_cnt_t output_consume_cnt,
    input logic flush
  );
    if (flush) return '0;
    return get_input_insert_cnt(valid_cnt, buffer, head_idx, count, output_consume_cnt, flush);
  endfunction

  function automatic issue_cnt_t get_input_insert_cnt(
    input issue_cnt_t valid_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count,
    input issue_cnt_t output_consume_cnt,
    input logic flush
  );
    queue_cnt_t free_cnt;
    if (flush) return '0;
    free_cnt = queue_cnt_t'(FUSION_QUEUE_SIZE) -
               (count - queue_cnt_t'(get_output_raw_consume_cnt(
                   output_consume_cnt,
                   buffer,
                   head_idx,
                   count
               )));
    return min_issue_cnt(valid_cnt, queue_cnt_to_issue_cnt(free_cnt));
  endfunction

  function automatic issue_cnt_t get_output_raw_consume_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    issue_cnt_t output_cnt;
    issue_cnt_t raw_cnt;

    output_cnt = '0;
    raw_cnt = '0;
    for (int i = 0; i < FUSION_QUEUE_SIZE; i++) begin
      if (raw_cnt < issue_cnt_t'(count) &&
          output_cnt < consume_cnt &&
          output_cnt < get_output_cnt(buffer, head_idx, count)) begin
        if (can_fuse_at(buffer, head_idx, count, raw_cnt)) begin
          raw_cnt += issue_cnt_t'(2);
        end else begin
          raw_cnt += issue_cnt_t'(1);
        end
        output_cnt++;
      end
    end
    return raw_cnt;
  endfunction

  function automatic instr_packet_batch_t get_output_packet(
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    instr_packet_batch_t instr_packet;
    issue_cnt_t output_cnt;
    issue_cnt_t raw_cnt;

    output_cnt = '0;
    raw_cnt = '0;
    instr_packet = '{default: '0};
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (raw_cnt < issue_cnt_t'(count)) begin
        if (can_fuse_at(buffer, head_idx, count, raw_cnt)) begin
          instr_packet[int'(output_cnt)] = get_fused_packet(
              buffer[get_rd_idx(head_idx, int'(raw_cnt))],
              buffer[get_rd_idx(head_idx, int'(raw_cnt) + 1)]
          );
          raw_cnt += issue_cnt_t'(2);
        end else begin
          instr_packet[int'(output_cnt)] = buffer[get_rd_idx(head_idx, int'(raw_cnt))];
          raw_cnt += issue_cnt_t'(1);
        end
        output_cnt++;
      end
    end
    return instr_packet;
  endfunction

  function automatic issue_cnt_t get_output_cnt(
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    issue_cnt_t output_cnt;
    issue_cnt_t raw_cnt;

    output_cnt = '0;
    raw_cnt = '0;
    for (int i = 0; i < FUSION_QUEUE_SIZE; i++) begin
      if (raw_cnt < issue_cnt_t'(count) && output_cnt < issue_cnt_t'(ISSUE_WIDTH)) begin
        if (can_fuse_at(buffer, head_idx, count, raw_cnt)) begin
          raw_cnt += issue_cnt_t'(2);
        end else begin
          raw_cnt += issue_cnt_t'(1);
        end
        output_cnt++;
      end
    end
    return output_cnt;
  endfunction

  function automatic issue_cnt_t get_consumed_lui_addi_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    return get_consumed_fuse_type_cnt(consume_cnt, buffer, head_idx, count, FUSE_LUI_ADDI);
  endfunction

  function automatic issue_cnt_t get_consumed_auipc_addi_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    return get_consumed_fuse_type_cnt(consume_cnt, buffer, head_idx, count, FUSE_AUIPC_ADDI);
  endfunction

  function automatic issue_cnt_t get_consumed_lui_addiw_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    return get_consumed_fuse_type_cnt(consume_cnt, buffer, head_idx, count, FUSE_LUI_ADDIW);
  endfunction

  function automatic issue_cnt_t get_consumed_auipc_addiw_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    return get_consumed_fuse_type_cnt(consume_cnt, buffer, head_idx, count, FUSE_AUIPC_ADDIW);
  endfunction

  function automatic issue_cnt_t get_consumed_lui_load_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    return get_consumed_fuse_type_cnt(consume_cnt, buffer, head_idx, count, FUSE_LUI_LOAD);
  endfunction

  function automatic issue_cnt_t get_consumed_auipc_load_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    return get_consumed_fuse_type_cnt(consume_cnt, buffer, head_idx, count, FUSE_AUIPC_LOAD);
  endfunction

  function automatic issue_cnt_t get_consumed_addi_load_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    return get_consumed_fuse_type_cnt(consume_cnt, buffer, head_idx, count, FUSE_ADDI_LOAD);
  endfunction

  function automatic issue_cnt_t get_consumed_lui_jalr_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    return get_consumed_fuse_type_cnt(consume_cnt, buffer, head_idx, count, FUSE_LUI_JALR);
  endfunction

  function automatic issue_cnt_t get_consumed_auipc_jalr_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count
  );
    return get_consumed_fuse_type_cnt(consume_cnt, buffer, head_idx, count, FUSE_AUIPC_JALR);
  endfunction

  function automatic issue_cnt_t get_consumed_fuse_type_cnt(
    input issue_cnt_t consume_cnt,
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count,
    input fuse_type_e fuse_type
  );
    issue_cnt_t output_cnt;
    issue_cnt_t raw_cnt;
    issue_cnt_t fuse_cnt;

    output_cnt = '0;
    raw_cnt = '0;
    fuse_cnt = '0;
    for (int i = 0; i < FUSION_QUEUE_SIZE; i++) begin
      if (raw_cnt < issue_cnt_t'(count) &&
          output_cnt < consume_cnt &&
          output_cnt < get_output_cnt(buffer, head_idx, count)) begin
        if (can_fuse_at(buffer, head_idx, count, raw_cnt)) begin
          if (get_fuse_type(
              buffer[get_rd_idx(head_idx, int'(raw_cnt))],
              buffer[get_rd_idx(head_idx, int'(raw_cnt) + 1)]
          ) == fuse_type) begin
            fuse_cnt++;
          end
          raw_cnt += issue_cnt_t'(2);
        end else begin
          raw_cnt += issue_cnt_t'(1);
        end
        output_cnt++;
      end
    end
    return fuse_cnt;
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

  function automatic logic can_fuse_at(
    input instr_packet_t buffer[FUSION_QUEUE_SIZE],
    input queue_idx_t head_idx,
    input queue_cnt_t count,
    input issue_cnt_t raw_idx
  );
    return raw_idx + issue_cnt_t'(1) < issue_cnt_t'(count) &&
           get_fuse_type(
               buffer[get_rd_idx(head_idx, int'(raw_idx))],
               buffer[get_rd_idx(head_idx, int'(raw_idx) + 1)]
           ) != FUSE_NONE;
  endfunction

  function automatic logic is_alu_add(input instr_packet_t packet);
    return packet.generic_instr.instr_type == core_common_pkg::INSTR_ALU &&
           packet.generic_instr.instr.alu_instr.arith == core_common_pkg::ALU_ADD &&
           !packet.generic_instr.instr.alu_instr.wd &&
           !packet.generic_instr.instr.alu_instr.sgn;
  endfunction

  function automatic logic is_alu_addw(input instr_packet_t packet);
    return packet.generic_instr.instr_type == core_common_pkg::INSTR_ALU &&
           packet.generic_instr.instr.alu_instr.arith == core_common_pkg::ALU_ADD &&
           packet.generic_instr.instr.alu_instr.wd &&
           !packet.generic_instr.instr.alu_instr.sgn;
  endfunction

  function automatic instr_packet_t make_input_packet(input decode_packet_t decode_packet);
    instr_packet_t packet;
    packet = '{
      generic_instr: decode_packet.generic_instr,
      reg_path: decode_packet.reg_path,
      instr_word: decode_packet.instr_word,
      fuse_head_instr_word: '0,
      pc: decode_packet.pc,
      fuse_cnt: '0
    };
    return packet;
  endfunction

  function automatic logic is_lui(input instr_packet_t packet);
    return packet.instr_word[6:0] == OPCODE_LUI;
  endfunction

  function automatic logic is_auipc(input instr_packet_t packet);
    return packet.instr_word[6:0] == OPCODE_AUIPC;
  endfunction

  function automatic logic is_lui_or_auipc(input instr_packet_t packet);
    return is_alu_add(packet) &&
           (is_lui(packet) || is_auipc(packet)) &&
           packet.reg_path.dst.wen &&
           packet.reg_path.dst.rd != '0 &&
           packet.reg_path.src.rs1 == '0 &&
           !packet.reg_path.src.use_rs2;
  endfunction

  function automatic logic is_addi(input instr_packet_t packet);
    return is_alu_add(packet) &&
           packet.instr_word[6:0] == OPCODE_OP_IMM &&
           packet.instr_word[14:12] == 3'b000 &&
           packet.reg_path.dst.wen &&
           !packet.reg_path.src.use_rs2;
  endfunction

  function automatic logic is_addiw(input instr_packet_t packet);
    return is_alu_addw(packet) &&
           packet.instr_word[6:0] == OPCODE_OP_IMM_32 &&
           packet.instr_word[14:12] == 3'b000 &&
           packet.reg_path.dst.wen &&
           !packet.reg_path.src.use_rs2;
  endfunction

  function automatic logic is_load(input instr_packet_t packet);
    return packet.generic_instr.instr_type == core_common_pkg::INSTR_LS &&
           packet.generic_instr.instr.ls_instr.ls_type == core_common_pkg::LS_LOAD &&
           packet.instr_word[6:0] == OPCODE_LOAD &&
           packet.reg_path.dst.wen &&
           !packet.reg_path.src.use_rs2;
  endfunction

  function automatic logic is_jalr(input instr_packet_t packet);
    return packet.generic_instr.instr_type == core_common_pkg::INSTR_BR &&
           packet.generic_instr.instr.br_instr.jmp &&
           !packet.generic_instr.instr.br_instr.use_pc &&
           packet.instr_word[6:0] == OPCODE_JALR &&
           packet.instr_word[14:12] == 3'b000 &&
           packet.reg_path.dst.wen &&
           !packet.reg_path.src.use_rs2;
  endfunction

  function automatic logic can_fuse_base_overwrite_pair(
    input instr_packet_t lhs,
    input instr_packet_t rhs
  );
    return is_lui_or_auipc(lhs) &&
           rhs.reg_path.src.rs1 == lhs.reg_path.dst.rd &&
           rhs.reg_path.dst.rd == lhs.reg_path.dst.rd;
  endfunction

  function automatic logic can_fuse_addi_load_pair(
    input instr_packet_t lhs,
    input instr_packet_t rhs
  );
    return is_addi(lhs) &&
           is_load(rhs) &&
           lhs.reg_path.dst.rd != '0 &&
           rhs.reg_path.src.rs1 == lhs.reg_path.dst.rd &&
           rhs.reg_path.dst.rd == lhs.reg_path.dst.rd;
  endfunction

  function automatic fuse_type_e get_fuse_type(
    input instr_packet_t lhs,
    input instr_packet_t rhs
  );
    if (can_fuse_base_overwrite_pair(lhs, rhs)) begin
      if (is_addi(rhs)) begin
        if (is_lui(lhs) && FUSION_LUI_ADDI_ENABLE) return FUSE_LUI_ADDI;
        if (is_auipc(lhs) && FUSION_AUIPC_ADDI_ENABLE) return FUSE_AUIPC_ADDI;
      end
      if (is_addiw(rhs)) begin
        if (is_lui(lhs) && FUSION_LUI_ADDIW_ENABLE) return FUSE_LUI_ADDIW;
        if (is_auipc(lhs) && FUSION_AUIPC_ADDIW_ENABLE) return FUSE_AUIPC_ADDIW;
      end
      if (is_load(rhs)) begin
        if (is_lui(lhs) && FUSION_LUI_LOAD_ENABLE) return FUSE_LUI_LOAD;
        if (is_auipc(lhs) && FUSION_AUIPC_LOAD_ENABLE) return FUSE_AUIPC_LOAD;
      end
      if (is_jalr(rhs)) begin
        if (is_lui(lhs) && FUSION_LUI_JALR_ENABLE) return FUSE_LUI_JALR;
        if (is_auipc(lhs) && FUSION_AUIPC_JALR_ENABLE) return FUSE_AUIPC_JALR;
      end
    end
    if (can_fuse_addi_load_pair(lhs, rhs) && FUSION_ADDI_LOAD_ENABLE) begin
      return FUSE_ADDI_LOAD;
    end
    return FUSE_NONE;
  endfunction

  function automatic instr_packet_t get_fused_packet(
    input instr_packet_t lhs,
    input instr_packet_t rhs
  );
    instr_packet_t packet;
    packet = rhs;
    if (get_fuse_type(lhs, rhs) == FUSE_ADDI_LOAD) begin
      packet.reg_path.src.rs1 = lhs.reg_path.src.rs1;
    end else begin
      packet.reg_path.src.rs1 = '0;
    end
    packet.reg_path.src.rs2 = '0;
    packet.reg_path.src.use_rs2 = 1'b0;
    packet.reg_path.src.imm = lhs.reg_path.src.imm + rhs.reg_path.src.imm;
    packet.fuse_head_instr_word = lhs.instr_word;
    packet.fuse_cnt = lhs.fuse_cnt + rhs.fuse_cnt + core_common_pkg::fuse_cnt_t'(1);
    return packet;
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "occupancy=%0d fuse_lui_addi=%0d fuse_auipc_addi=%0d fuse_lui_addiw=%0d fuse_auipc_addiw=%0d fuse_lui_load=%0d fuse_auipc_load=%0d fuse_addi_load=%0d fuse_lui_jalr=%0d fuse_auipc_jalr=%0d fuse_total=%0d curr_occupancy=%0d in_cnt=%0d out_cnt=%0d out_consume=%0d flush=%0b\n",
`ifndef SYNTHESIS
          perf_occupancy_cycles,
          perf_lui_addi_fusions,
          perf_auipc_addi_fusions,
          perf_lui_addiw_fusions,
          perf_auipc_addiw_fusions,
          perf_lui_load_fusions,
          perf_auipc_load_fusions,
          perf_addi_load_fusions,
          perf_lui_jalr_fusions,
          perf_auipc_jalr_fusions,
          perf_lui_addi_fusions + perf_auipc_addi_fusions +
              perf_lui_addiw_fusions + perf_auipc_addiw_fusions +
              perf_lui_load_fusions + perf_auipc_load_fusions +
              perf_addi_load_fusions + perf_lui_jalr_fusions +
              perf_auipc_jalr_fusions,
`else
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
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
