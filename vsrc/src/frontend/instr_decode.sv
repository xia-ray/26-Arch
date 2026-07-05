`ifndef FRONTEND_INSTR_DECODE_SV
`define FRONTEND_INSTR_DECODE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/frontend/interface.sv"
`endif

module instr_decode
  import common::addr_t;
  import common::creg_addr_t;
  import common::word_t;
  import core_conf_pkg::ISSUE_WIDTH;
  import core_common_pkg::instr_word_t;
  import core_frontend_pkg::decode_packet_t;
  import core_frontend_pkg::fetch_packet_t;
(
    input logic clk, rst,
    if_id_reg.dst if_id_reg_dst_i,
    id_fusion_reg.src id_fusion_reg_src_o
);

  localparam logic[6:0] OPCODE_OP_IMM    = 7'b0010011;
  localparam logic[6:0] OPCODE_OP_IMM_32 = 7'b0011011;
  localparam logic[6:0] OPCODE_OP        = 7'b0110011;
  localparam logic[6:0] OPCODE_OP_32     = 7'b0111011;
  localparam logic[6:0] OPCODE_LOAD      = 7'b0000011;
  localparam logic[6:0] OPCODE_STORE     = 7'b0100011;
  localparam logic[6:0] OPCODE_BRANCH    = 7'b1100011;
  localparam logic[6:0] OPCODE_JALR      = 7'b1100111;
  localparam logic[6:0] OPCODE_JAL       = 7'b1101111;
  localparam logic[6:0] OPCODE_LUI       = 7'b0110111;
  localparam logic[6:0] OPCODE_AUIPC     = 7'b0010111;
  localparam instr_word_t TEST_END_INSTR = 32'h0005_006b;

  typedef core_common_pkg::issue_size_t issue_cnt_t;
  typedef decode_packet_t decode_packet_batch_t[ISSUE_WIDTH];

  issue_cnt_t valid_cnt_d;
  decode_packet_batch_t decode_packet_d;

  assign if_id_reg_dst_i.flush = id_fusion_reg_src_o.flush;
  assign if_id_reg_dst_i.flush_info = id_fusion_reg_src_o.flush_info;
  assign if_id_reg_dst_i.consume = get_input_consume(
      if_id_reg_dst_i.valid,
      id_fusion_reg_src_o.valid_cnt,
      id_fusion_reg_src_o.consume_cnt,
      id_fusion_reg_src_o.flush
  );

  /* Combination Block for the Register Values Next Cycle */
  always_comb begin
    valid_cnt_d = get_consumed_valid_cnt(
        id_fusion_reg_src_o.valid_cnt,
        id_fusion_reg_src_o.consume_cnt
    );
    decode_packet_d = get_consumed_decode_packet(
        id_fusion_reg_src_o.decode_packet,
        id_fusion_reg_src_o.valid_cnt,
        id_fusion_reg_src_o.consume_cnt
    );

    if (get_input_consume(
        if_id_reg_dst_i.valid,
        id_fusion_reg_src_o.valid_cnt,
        id_fusion_reg_src_o.consume_cnt,
        id_fusion_reg_src_o.flush
    )) begin
      valid_cnt_d = get_input_valid_cnt(if_id_reg_dst_i.valid);
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        decode_packet_d[i] = get_compacted_decode_packet(
            if_id_reg_dst_i.fetch_packet,
            if_id_reg_dst_i.valid,
            issue_cnt_t'(i)
        );
      end
    end

    if (id_fusion_reg_src_o.flush) begin
      valid_cnt_d = '0;
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        decode_packet_d[i] = '0;
      end
    end
  end

  /* FF Block to Drive the Register */
  always_ff @(posedge clk) begin
    if (rst) begin
      id_fusion_reg_src_o.valid_cnt <= '0;
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        id_fusion_reg_src_o.decode_packet[i] <= '0;
      end
    end else begin
      id_fusion_reg_src_o.valid_cnt <= valid_cnt_d;
      id_fusion_reg_src_o.decode_packet <= decode_packet_d;
    end
  end

  /* Function */
  function automatic logic get_input_consume(
    input logic[ISSUE_WIDTH - 1 : 0] if_id_valid,
    input issue_cnt_t id_fusion_valid_cnt,
    input issue_cnt_t consume_cnt,
    input logic flush
  );
    return get_output_ready(id_fusion_valid_cnt, consume_cnt) &&
           get_output_valid(if_id_valid) &&
           !flush;
  endfunction

  function automatic logic get_output_valid(
    input logic[ISSUE_WIDTH - 1 : 0] valid
  );
    return |valid;
  endfunction

  function automatic logic get_output_ready(
    input issue_cnt_t valid_cnt,
    input issue_cnt_t consume_cnt
  );
    return get_consumed_valid_cnt(valid_cnt, consume_cnt) == '0;
  endfunction

  function automatic issue_cnt_t get_consumed_valid_cnt(
    input issue_cnt_t valid_cnt,
    input issue_cnt_t consume_cnt
  );
    if (consume_cnt > valid_cnt) begin
      return '0;
    end
    return valid_cnt - consume_cnt;
  endfunction

  function automatic decode_packet_batch_t get_consumed_decode_packet(
    input decode_packet_batch_t decode_packet,
    input issue_cnt_t valid_cnt,
    input issue_cnt_t consume_cnt
  );
    decode_packet_batch_t consumed_decode_packet;
    int src_idx;

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      src_idx = i + int'(consume_cnt);
      consumed_decode_packet[i] = src_idx < int'(valid_cnt) ? decode_packet[src_idx] : '0;
    end
    return consumed_decode_packet;
  endfunction

  function automatic issue_cnt_t get_input_valid_cnt(input logic[ISSUE_WIDTH - 1 : 0] valid);
    issue_cnt_t cnt;

    cnt = '0;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (valid[i]) begin
        cnt++;
      end
    end
    return cnt;
  endfunction

  function automatic decode_packet_t get_compacted_decode_packet(
    input fetch_packet_t fetch_packet[ISSUE_WIDTH],
    input logic[ISSUE_WIDTH - 1 : 0] valid,
    input issue_cnt_t packet_idx
  );
    issue_cnt_t seen_cnt;
    decode_packet_t decode_packet;

    seen_cnt = '0;
    decode_packet = '0;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (valid[i]) begin
        if (seen_cnt == packet_idx) begin
          decode_packet = get_decode_packet(fetch_packet[i]);
        end
        seen_cnt++;
      end
    end
    return decode_packet;
  endfunction

  function automatic decode_packet_t get_decode_packet(
    input fetch_packet_t fetch_packet
  );
    instr_word_t instr_word;
    logic[6:0] opcode;
    logic[2:0] funct3;
    logic[6:0] funct7;
    creg_addr_t rd, rs1, rs2;
    decode_packet_t decode_packet;

    instr_word = fetch_packet.instr_word;
    opcode = get_opcode(instr_word);
    funct3 = get_funct3(instr_word);
    funct7 = get_funct7(instr_word);
    rd = get_rd(instr_word);
    rs1 = get_rs1(instr_word);
    rs2 = get_rs2(instr_word);

    decode_packet = get_default_decode_packet(fetch_packet, rs1, rs2, rd);

    unique case (opcode)
      OPCODE_LUI: begin
        decode_packet.generic_instr = make_generic_alu_instr(
            core_common_pkg::ALU_ADD, 1'b0, 1'b0
        );
        decode_packet.reg_path.src = '{rs1: '0, rs2: '0, use_rs2: 1'b0,
                                       imm: get_imm_u(instr_word)};
        decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
      end

      OPCODE_AUIPC: begin
        decode_packet.generic_instr = make_generic_alu_instr(
            core_common_pkg::ALU_ADD, 1'b0, 1'b0
        );
        decode_packet.reg_path.src = '{rs1: '0, rs2: '0, use_rs2: 1'b0,
                                       imm: fetch_packet.pc + get_imm_u(instr_word)};
        decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
      end

      OPCODE_JAL: begin
        decode_packet.generic_instr = make_generic_br_instr(
            1'b1,
            1'b1,
            is_call_rd(rd),
            1'b0,
            core_common_pkg::BR_BEQ,
            fetch_packet.pred_info
        );
        decode_packet.reg_path.src = '{rs1: '0, rs2: '0, use_rs2: 1'b0,
                                       imm: get_imm_j(instr_word)};
        decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
      end

      OPCODE_JALR: begin
        if (funct3 == 3'b000) begin
          decode_packet.generic_instr = make_generic_br_instr(
              1'b1,
              1'b0,
              is_call_rd(rd),
              is_return_jalr(rd, rs1, get_imm_i(instr_word)),
              core_common_pkg::BR_BEQ,
              fetch_packet.pred_info
          );
          decode_packet.reg_path.src = '{rs1: rs1, rs2: '0, use_rs2: 1'b0,
                                         imm: get_imm_i(instr_word)};
          decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
        end
      end

      OPCODE_BRANCH: begin
        decode_packet.generic_instr = make_generic_br_instr(
            1'b0, 1'b1, 1'b0, 1'b0, get_br_type(funct3), fetch_packet.pred_info
        );
        decode_packet.reg_path.src = '{rs1: rs1, rs2: rs2, use_rs2: 1'b1,
                                       imm: get_imm_b(instr_word)};
        decode_packet.reg_path.dst = '{wen: 1'b0, rd: rd};
      end

      OPCODE_LOAD: begin
        decode_packet.generic_instr = make_generic_ls_instr(
            core_common_pkg::LS_LOAD, get_ls_size(funct3), get_load_sgn(funct3)
        );
        decode_packet.reg_path.src = '{rs1: rs1, rs2: '0, use_rs2: 1'b0,
                                       imm: get_imm_i(instr_word)};
        decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
      end

      OPCODE_STORE: begin
        decode_packet.generic_instr = make_generic_ls_instr(
            core_common_pkg::LS_STORE, get_ls_size(funct3), 1'b0
        );
        decode_packet.reg_path.src = '{rs1: rs1, rs2: rs2, use_rs2: 1'b1,
                                       imm: get_imm_s(instr_word)};
        decode_packet.reg_path.dst = '{wen: 1'b0, rd: rd};
      end

      OPCODE_OP_IMM: begin
        decode_packet.generic_instr = get_op_imm_instr(funct3, funct7);
        decode_packet.reg_path.src = '{rs1: rs1, rs2: '0, use_rs2: 1'b0,
                                       imm: get_imm_i(instr_word)};
        decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
      end

      OPCODE_OP_IMM_32: begin
        decode_packet.generic_instr = get_op_imm_32_instr(funct3, funct7);
        decode_packet.reg_path.src = '{rs1: rs1, rs2: '0, use_rs2: 1'b0,
                                       imm: get_imm_i(instr_word)};
        decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
      end

      OPCODE_OP: begin
        decode_packet.generic_instr = get_op_instr(funct3, funct7);
        decode_packet.reg_path.src = '{rs1: rs1, rs2: rs2, use_rs2: 1'b1,
                                       imm: '0};
        decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
      end

      OPCODE_OP_32: begin
        decode_packet.generic_instr = get_op_32_instr(funct3, funct7);
        decode_packet.reg_path.src = '{rs1: rs1, rs2: rs2, use_rs2: 1'b1,
                                       imm: '0};
        decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
      end

      default: begin
        if (instr_word == TEST_END_INSTR) begin
          decode_packet = get_default_decode_packet(fetch_packet, '0, '0, '0);
        end
      end
    endcase

    return decode_packet;
  endfunction

  function automatic decode_packet_t get_default_decode_packet(
    input fetch_packet_t fetch_packet,
    input creg_addr_t rs1,
    input creg_addr_t rs2,
    input creg_addr_t rd
  );
    return '{
      generic_instr: make_generic_alu_instr(core_common_pkg::ALU_NONE, 1'b0, 1'b0),
      reg_path: '{
        src: '{rs1: rs1, rs2: rs2, use_rs2: 1'b0,
               imm: get_imm_i(fetch_packet.instr_word)},
        dst: '{wen: 1'b0, rd: rd}
      },
      instr_word: fetch_packet.instr_word,
      pc: fetch_packet.pc
    };
  endfunction

  function automatic core_common_pkg::generic_instr_t get_op_imm_instr(
    input logic[2:0] funct3,
    input logic[6:0] funct7
  );
    unique case (funct3)
      3'b000: return make_generic_alu_instr(core_common_pkg::ALU_ADD, 1'b0, 1'b0);
      3'b010: return make_generic_alu_instr(core_common_pkg::ALU_LT, 1'b0, 1'b1);
      3'b011: return make_generic_alu_instr(core_common_pkg::ALU_LT, 1'b0, 1'b0);
      3'b100: return make_generic_alu_instr(core_common_pkg::ALU_XOR, 1'b0, 1'b0);
      3'b110: return make_generic_alu_instr(core_common_pkg::ALU_OR, 1'b0, 1'b0);
      3'b111: return make_generic_alu_instr(core_common_pkg::ALU_AND, 1'b0, 1'b0);
      3'b001: return make_generic_alu_instr(core_common_pkg::ALU_SL, 1'b0, 1'b0);
      3'b101: return make_generic_alu_instr(core_common_pkg::ALU_SR, 1'b0,
                                            funct7[5]);
      default: return make_generic_alu_instr(core_common_pkg::ALU_NONE, 1'b0, 1'b0);
    endcase
  endfunction

  function automatic core_common_pkg::generic_instr_t get_op_imm_32_instr(
    input logic[2:0] funct3,
    input logic[6:0] funct7
  );
    unique case (funct3)
      3'b000: return make_generic_alu_instr(core_common_pkg::ALU_ADD, 1'b1, 1'b1);
      3'b001: return make_generic_alu_instr(core_common_pkg::ALU_SL, 1'b1, 1'b0);
      3'b101: return make_generic_alu_instr(core_common_pkg::ALU_SR, 1'b1,
                                            funct7[5]);
      default: return make_generic_alu_instr(core_common_pkg::ALU_NONE, 1'b0, 1'b0);
    endcase
  endfunction

  function automatic core_common_pkg::generic_instr_t get_op_instr(
    input logic[2:0] funct3,
    input logic[6:0] funct7
  );
    unique case ({funct7, funct3})
      10'b0000000_000: return make_generic_alu_instr(core_common_pkg::ALU_ADD,
                                                      1'b0, 1'b0);
      10'b0100000_000: return make_generic_alu_instr(core_common_pkg::ALU_SUB,
                                                      1'b0, 1'b0);
      10'b0000000_001: return make_generic_alu_instr(core_common_pkg::ALU_SL,
                                                      1'b0, 1'b0);
      10'b0000000_010: return make_generic_alu_instr(core_common_pkg::ALU_LT,
                                                      1'b0, 1'b1);
      10'b0000000_011: return make_generic_alu_instr(core_common_pkg::ALU_LT,
                                                      1'b0, 1'b0);
      10'b0000000_100: return make_generic_alu_instr(core_common_pkg::ALU_XOR,
                                                      1'b0, 1'b0);
      10'b0000000_101: return make_generic_alu_instr(core_common_pkg::ALU_SR,
                                                      1'b0, 1'b0);
      10'b0100000_101: return make_generic_alu_instr(core_common_pkg::ALU_SR,
                                                      1'b0, 1'b1);
      10'b0000000_110: return make_generic_alu_instr(core_common_pkg::ALU_OR,
                                                      1'b0, 1'b0);
      10'b0000000_111: return make_generic_alu_instr(core_common_pkg::ALU_AND,
                                                      1'b0, 1'b0);
      10'b0000001_000: return make_generic_mul_instr(core_common_pkg::MUL_LOW,
                                                      1'b0, 1'b1, 1'b1);
      10'b0000001_001: return make_generic_mul_instr(core_common_pkg::MUL_HIGH,
                                                      1'b0, 1'b1, 1'b1);
      10'b0000001_010: return make_generic_mul_instr(core_common_pkg::MUL_HIGH,
                                                      1'b0, 1'b1, 1'b0);
      10'b0000001_011: return make_generic_mul_instr(core_common_pkg::MUL_HIGH,
                                                      1'b0, 1'b0, 1'b0);
      10'b0000001_100: return make_generic_div_instr(core_common_pkg::DIV_OP,
                                                      1'b0, 1'b1);
      10'b0000001_101: return make_generic_div_instr(core_common_pkg::DIV_OP,
                                                      1'b0, 1'b0);
      10'b0000001_110: return make_generic_div_instr(core_common_pkg::REM_OP,
                                                      1'b0, 1'b1);
      10'b0000001_111: return make_generic_div_instr(core_common_pkg::REM_OP,
                                                      1'b0, 1'b0);
      default: return make_generic_alu_instr(core_common_pkg::ALU_NONE, 1'b0, 1'b0);
    endcase
  endfunction

  function automatic core_common_pkg::generic_instr_t get_op_32_instr(
    input logic[2:0] funct3,
    input logic[6:0] funct7
  );
    unique case ({funct7, funct3})
      10'b0000000_000: return make_generic_alu_instr(core_common_pkg::ALU_ADD,
                                                      1'b1, 1'b1);
      10'b0100000_000: return make_generic_alu_instr(core_common_pkg::ALU_SUB,
                                                      1'b1, 1'b1);
      10'b0000000_001: return make_generic_alu_instr(core_common_pkg::ALU_SL,
                                                      1'b1, 1'b0);
      10'b0000000_101: return make_generic_alu_instr(core_common_pkg::ALU_SR,
                                                      1'b1, 1'b0);
      10'b0100000_101: return make_generic_alu_instr(core_common_pkg::ALU_SR,
                                                      1'b1, 1'b1);
      10'b0000001_000: return make_generic_mul_instr(core_common_pkg::MUL_LOW,
                                                      1'b1, 1'b1, 1'b1);
      10'b0000001_100: return make_generic_div_instr(core_common_pkg::DIV_OP,
                                                      1'b1, 1'b1);
      10'b0000001_101: return make_generic_div_instr(core_common_pkg::DIV_OP,
                                                      1'b1, 1'b0);
      10'b0000001_110: return make_generic_div_instr(core_common_pkg::REM_OP,
                                                      1'b1, 1'b1);
      10'b0000001_111: return make_generic_div_instr(core_common_pkg::REM_OP,
                                                      1'b1, 1'b0);
      default: return make_generic_alu_instr(core_common_pkg::ALU_NONE, 1'b0, 1'b0);
    endcase
  endfunction

  function automatic core_common_pkg::generic_instr_t make_generic_alu_instr(
    input core_common_pkg::arith_e arith,
    input logic wd,
    input logic sgn
  );
    core_common_pkg::instr_val_t instr;
    instr = '0;
    instr.alu_instr = '{arith: arith, wd: wd, sgn: sgn};
    return '{instr_type: core_common_pkg::INSTR_ALU, instr: instr};
  endfunction

  function automatic core_common_pkg::generic_instr_t make_generic_mul_instr(
    input core_common_pkg::mul_op_e mul_op,
    input logic wd,
    input logic lhs_sgn,
    input logic rhs_sgn
  );
    core_common_pkg::instr_val_t instr;
    instr = '0;
    instr.mul_instr = '{
      mul_op: mul_op, wd: wd, lhs_sgn: lhs_sgn, rhs_sgn: rhs_sgn
    };
    return '{instr_type: core_common_pkg::INSTR_MUL, instr: instr};
  endfunction

  function automatic core_common_pkg::generic_instr_t make_generic_div_instr(
    input core_common_pkg::div_op_e div_op,
    input logic wd,
    input logic sgn
  );
    core_common_pkg::instr_val_t instr;
    instr = '0;
    instr.div_instr = '{div_op: div_op, wd: wd, sgn: sgn};
    return '{instr_type: core_common_pkg::INSTR_DIV, instr: instr};
  endfunction

  function automatic core_common_pkg::generic_instr_t make_generic_ls_instr(
    input core_common_pkg::ls_type_e ls_type,
    input common::msize_t size,
    input logic sgn
  );
    core_common_pkg::instr_val_t instr;
    instr = '0;
    instr.ls_instr = '{ls_type: ls_type, size: size, sgn: sgn};
    return '{instr_type: core_common_pkg::INSTR_LS, instr: instr};
  endfunction

  function automatic core_common_pkg::generic_instr_t make_generic_br_instr(
    input logic jmp,
    input logic use_pc,
    input logic is_call,
    input logic is_ret,
    input core_common_pkg::br_type_e br_type,
    input core_common_pkg::pred_info_t pred_info
  );
    core_common_pkg::instr_val_t instr;
    instr = '0;
    instr.br_instr = '{
      jmp: jmp,
      use_pc: use_pc,
      is_call: is_call,
      is_ret: is_ret,
      br_type: br_type,
      pred_info: pred_info
    };
    return '{instr_type: core_common_pkg::INSTR_BR, instr: instr};
  endfunction

  function automatic logic is_link_reg(input creg_addr_t reg_addr);
    return reg_addr == creg_addr_t'(5'd1) || reg_addr == creg_addr_t'(5'd5);
  endfunction

  function automatic logic is_call_rd(input creg_addr_t rd);
    return is_link_reg(rd);
  endfunction

  function automatic logic is_return_jalr(
    input creg_addr_t rd,
    input creg_addr_t rs1,
    input word_t imm
  );
    return rd == '0 && is_link_reg(rs1) && imm == '0;
  endfunction

  function automatic core_common_pkg::br_type_e get_br_type(
    input logic[2:0] funct3
  );
    unique case (funct3)
      3'b000: return core_common_pkg::BR_BEQ;
      3'b001: return core_common_pkg::BR_BNE;
      3'b100: return core_common_pkg::BR_BLT;
      3'b101: return core_common_pkg::BR_BGE;
      3'b110: return core_common_pkg::BR_BLTU;
      3'b111: return core_common_pkg::BR_BGEU;
      default: return core_common_pkg::BR_BEQ;
    endcase
  endfunction

  function automatic common::msize_t get_ls_size(input logic[2:0] funct3);
    unique case (funct3[1:0])
      2'b00: return common::MSIZE1;
      2'b01: return common::MSIZE2;
      2'b10: return common::MSIZE4;
      2'b11: return common::MSIZE8;
      default: return common::MSIZE1;
    endcase
  endfunction

  function automatic logic get_load_sgn(input logic[2:0] funct3);
    return !funct3[2];
  endfunction

  function automatic logic[6:0] get_opcode(input instr_word_t instr_word);
    return instr_word[6:0];
  endfunction

  function automatic creg_addr_t get_rd(input instr_word_t instr_word);
    return instr_word[11:7];
  endfunction

  function automatic logic[2:0] get_funct3(input instr_word_t instr_word);
    return instr_word[14:12];
  endfunction

  function automatic creg_addr_t get_rs1(input instr_word_t instr_word);
    return instr_word[19:15];
  endfunction

  function automatic creg_addr_t get_rs2(input instr_word_t instr_word);
    return instr_word[24:20];
  endfunction

  function automatic logic[6:0] get_funct7(input instr_word_t instr_word);
    return instr_word[31:25];
  endfunction

  function automatic word_t get_imm_i(input instr_word_t instr_word);
    return word_t'($signed(instr_word[31:20]));
  endfunction

  function automatic word_t get_imm_s(input instr_word_t instr_word);
    return word_t'($signed({instr_word[31:25], instr_word[11:7]}));
  endfunction

  function automatic word_t get_imm_b(input instr_word_t instr_word);
    return word_t'($signed({instr_word[31], instr_word[7], instr_word[30:25],
                            instr_word[11:8], 1'b0}));
  endfunction

  function automatic word_t get_imm_u(input instr_word_t instr_word);
    return word_t'({{32{instr_word[31]}}, instr_word[31:12], 12'b0});
  endfunction

  function automatic word_t get_imm_j(input instr_word_t instr_word);
    return word_t'($signed({instr_word[31], instr_word[19:12], instr_word[20],
                            instr_word[30:21], 1'b0}));
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "if_cnt=%0d id_cnt=%0d consume_cnt=%0d flush=%0b\n",
          $countones(if_id_reg_dst_i.valid),
          id_fusion_reg_src_o.valid_cnt,
          id_fusion_reg_src_o.consume_cnt,
          id_fusion_reg_src_o.flush
        )
      );
      core_log_pkg::file_log(
        "instr_decode",
        $sformatf(
          "if_valid=%b id_valid_cnt=%0d consume_cnt=%0d flush=%0b first_pc=%016h first_instr=%08h\n",
          if_id_reg_dst_i.valid,
          valid_cnt_d,
          id_fusion_reg_src_o.consume_cnt,
          id_fusion_reg_src_o.flush,
          if_id_reg_dst_i.fetch_packet[0].pc,
          if_id_reg_dst_i.fetch_packet[0].instr_word
        )
      );
    end
  end

endmodule

`endif
