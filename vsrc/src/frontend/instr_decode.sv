`ifndef FRONTEND_INSTR_DECODE_SV
`define FRONTEND_INSTR_DECODE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/pipeline_com.sv"

module instr_decode (
    input logic clk_i,
    input logic rst_i,
    pipeline_com.dst fetch_packet_i,
    pipeline_com.src decode_packet_o
);

  typedef struct packed {
    logic valid;
    logic [6:0] opcode;
    logic [2:0] funct3;
    logic [6:0] funct7;
    core_common_pkg::instr_type_e instr_type;
    core_common_pkg::instr_val_t instr;
    logic use_rs2;
    logic dst_wen;
  } decode_entry_t;

  function automatic core_common_pkg::instr_val_t make_alu_instr(
      input core_common_pkg::arith_e arith, input logic wd, input logic sgn);
    make_alu_instr = '0;
    make_alu_instr.alu_instr = '{arith: arith, wd: wd, sgn: sgn};
  endfunction

  function automatic core_common_pkg::instr_val_t make_mul_instr(
      input core_common_pkg::mul_op_e mul_op, input logic wd, input logic lhs_sgn,
      input logic rhs_sgn);
    make_mul_instr = '0;
    make_mul_instr.mul_instr = '{mul_op: mul_op, wd: wd, lhs_sgn: lhs_sgn, rhs_sgn: rhs_sgn};
  endfunction

  function automatic core_common_pkg::instr_val_t make_div_instr(
      input core_common_pkg::div_op_e div_op, input logic wd, input logic sgn);
    make_div_instr = '0;
    make_div_instr.div_instr = '{div_op: div_op, wd: wd, sgn: sgn};
  endfunction

  function automatic core_common_pkg::instr_val_t make_ls_instr(
      input core_common_pkg::ls_type_e ls_type, input common::msize_t size, input logic sgn);
    make_ls_instr = '0;
    make_ls_instr.ls_instr = '{ls_type: ls_type, size: size, sgn: sgn};
  endfunction

  function automatic core_common_pkg::instr_val_t make_br_instr(
      input core_common_pkg::br_type_e br_type);
    make_br_instr = '0;
    make_br_instr.br_instr = '{jmp: 1'b0, use_pc: 1'b1, br_type: br_type, pred_info: '0};
  endfunction

  function automatic core_common_pkg::instr_val_t make_jmp_instr(input logic use_pc);
    make_jmp_instr = '0;
    make_jmp_instr.br_instr = '{
        jmp: 1'b1,
        use_pc: use_pc,
        br_type: core_common_pkg::BR_BEQ,
        pred_info: '0
    };
  endfunction

  localparam logic [6:0] OPCODE_OP_IMM = 7'b0010011;
  localparam logic [6:0] OPCODE_OP_IMM_32 = 7'b0011011;
  localparam logic [6:0] OPCODE_OP = 7'b0110011;
  localparam logic [6:0] OPCODE_OP_32 = 7'b0111011;
  localparam logic [6:0] OPCODE_LOAD = 7'b0000011;
  localparam logic [6:0] OPCODE_STORE = 7'b0100011;
  localparam logic [6:0] OPCODE_BRANCH = 7'b1100011;
  localparam logic [6:0] OPCODE_JALR = 7'b1100111;
  localparam logic [6:0] OPCODE_JAL = 7'b1101111;
  localparam logic [6:0] OPCODE_LUI = 7'b0110111;
  localparam logic [6:0] OPCODE_AUIPC = 7'b0010111;
  localparam core_common_pkg::instr_word_t TEST_END_INSTR = 32'h0005_006b;

  localparam int DECODE_TABLE_SIZE = 60;
  localparam decode_entry_t DECODE_TABLE[DECODE_TABLE_SIZE] = '{
      // RV64I LOAD
      '{
          1'b1,
          OPCODE_LOAD,
          3'b000,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_LOAD, common::MSIZE1, 1'b1),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_LOAD,
          3'b001,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_LOAD, common::MSIZE2, 1'b1),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_LOAD,
          3'b010,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_LOAD, common::MSIZE4, 1'b1),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_LOAD,
          3'b011,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_LOAD, common::MSIZE8, 1'b1),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_LOAD,
          3'b100,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_LOAD, common::MSIZE1, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_LOAD,
          3'b101,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_LOAD, common::MSIZE2, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_LOAD,
          3'b110,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_LOAD, common::MSIZE4, 1'b0),
          1'b0,
          1'b1
      },

      // RV64I STORE
      '{
          1'b1,
          OPCODE_STORE,
          3'b000,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_STORE, common::MSIZE1, 1'b0),
          1'b1,
          1'b0
      },
      '{
          1'b1,
          OPCODE_STORE,
          3'b001,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_STORE, common::MSIZE2, 1'b0),
          1'b1,
          1'b0
      },
      '{
          1'b1,
          OPCODE_STORE,
          3'b010,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_STORE, common::MSIZE4, 1'b0),
          1'b1,
          1'b0
      },
      '{
          1'b1,
          OPCODE_STORE,
          3'b011,
          7'b0000000,
          core_common_pkg::INSTR_LS,
          make_ls_instr(core_common_pkg::LS_STORE, common::MSIZE8, 1'b0),
          1'b1,
          1'b0
      },

      // RV64I BRANCH
      '{
          1'b1,
          OPCODE_BRANCH,
          3'b000,
          7'b0000000,
          core_common_pkg::INSTR_BR,
          make_br_instr(core_common_pkg::BR_BEQ),
          1'b1,
          1'b0
      },
      '{
          1'b1,
          OPCODE_BRANCH,
          3'b001,
          7'b0000000,
          core_common_pkg::INSTR_BR,
          make_br_instr(core_common_pkg::BR_BNE),
          1'b1,
          1'b0
      },
      '{
          1'b1,
          OPCODE_BRANCH,
          3'b100,
          7'b0000000,
          core_common_pkg::INSTR_BR,
          make_br_instr(core_common_pkg::BR_BLT),
          1'b1,
          1'b0
      },
      '{
          1'b1,
          OPCODE_BRANCH,
          3'b101,
          7'b0000000,
          core_common_pkg::INSTR_BR,
          make_br_instr(core_common_pkg::BR_BGE),
          1'b1,
          1'b0
      },
      '{
          1'b1,
          OPCODE_BRANCH,
          3'b110,
          7'b0000000,
          core_common_pkg::INSTR_BR,
          make_br_instr(core_common_pkg::BR_BLTU),
          1'b1,
          1'b0
      },
      '{
          1'b1,
          OPCODE_BRANCH,
          3'b111,
          7'b0000000,
          core_common_pkg::INSTR_BR,
          make_br_instr(core_common_pkg::BR_BGEU),
          1'b1,
          1'b0
      },

      // RV64I OP-IMM
      '{
          1'b1,
          OPCODE_OP_IMM,
          3'b000,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_ADD, 1'b0, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM,
          3'b010,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_LT, 1'b0, 1'b1),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM,
          3'b011,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_LT, 1'b0, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM,
          3'b100,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_XOR, 1'b0, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM,
          3'b110,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_OR, 1'b0, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM,
          3'b111,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_AND, 1'b0, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM,
          3'b001,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SL, 1'b0, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM,
          3'b101,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SR, 1'b0, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM,
          3'b101,
          7'b0100000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SR, 1'b0, 1'b1),
          1'b0,
          1'b1
      },

      // RV64I OP-IMM-32
      '{
          1'b1,
          OPCODE_OP_IMM_32,
          3'b000,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_ADD, 1'b1, 1'b1),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM_32,
          3'b001,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SL, 1'b1, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM_32,
          3'b101,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SR, 1'b1, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_IMM_32,
          3'b101,
          7'b0100000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SR, 1'b1, 1'b1),
          1'b0,
          1'b1
      },

      // RV64I OP
      '{
          1'b1,
          OPCODE_OP,
          3'b000,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_ADD, 1'b0, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b000,
          7'b0100000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SUB, 1'b0, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b001,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SL, 1'b0, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b010,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_LT, 1'b0, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b011,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_LT, 1'b0, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b100,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_XOR, 1'b0, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b101,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SR, 1'b0, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b101,
          7'b0100000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SR, 1'b0, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b110,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_OR, 1'b0, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b111,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_AND, 1'b0, 1'b0),
          1'b1,
          1'b1
      },

      // RV64M OP
      '{
          1'b1,
          OPCODE_OP,
          3'b000,
          7'b0000001,
          core_common_pkg::INSTR_MUL,
          make_mul_instr(core_common_pkg::MUL_LOW, 1'b0, 1'b1, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b001,
          7'b0000001,
          core_common_pkg::INSTR_MUL,
          make_mul_instr(core_common_pkg::MUL_HIGH, 1'b0, 1'b1, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b010,
          7'b0000001,
          core_common_pkg::INSTR_MUL,
          make_mul_instr(core_common_pkg::MUL_HIGH, 1'b0, 1'b1, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b011,
          7'b0000001,
          core_common_pkg::INSTR_MUL,
          make_mul_instr(core_common_pkg::MUL_HIGH, 1'b0, 1'b0, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b100,
          7'b0000001,
          core_common_pkg::INSTR_DIV,
          make_div_instr(core_common_pkg::DIV_OP, 1'b0, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b101,
          7'b0000001,
          core_common_pkg::INSTR_DIV,
          make_div_instr(core_common_pkg::DIV_OP, 1'b0, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b110,
          7'b0000001,
          core_common_pkg::INSTR_DIV,
          make_div_instr(core_common_pkg::REM_OP, 1'b0, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP,
          3'b111,
          7'b0000001,
          core_common_pkg::INSTR_DIV,
          make_div_instr(core_common_pkg::REM_OP, 1'b0, 1'b0),
          1'b1,
          1'b1
      },

      // RV64I OP-32
      '{
          1'b1,
          OPCODE_OP_32,
          3'b000,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_ADD, 1'b1, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_32,
          3'b000,
          7'b0100000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SUB, 1'b1, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_32,
          3'b001,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SL, 1'b1, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_32,
          3'b101,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SR, 1'b1, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_32,
          3'b101,
          7'b0100000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_SR, 1'b1, 1'b1),
          1'b1,
          1'b1
      },

      // RV64M OP-32
      '{
          1'b1,
          OPCODE_OP_32,
          3'b000,
          7'b0000001,
          core_common_pkg::INSTR_MUL,
          make_mul_instr(core_common_pkg::MUL_LOW, 1'b1, 1'b1, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_32,
          3'b100,
          7'b0000001,
          core_common_pkg::INSTR_DIV,
          make_div_instr(core_common_pkg::DIV_OP, 1'b1, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_32,
          3'b101,
          7'b0000001,
          core_common_pkg::INSTR_DIV,
          make_div_instr(core_common_pkg::DIV_OP, 1'b1, 1'b0),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_32,
          3'b110,
          7'b0000001,
          core_common_pkg::INSTR_DIV,
          make_div_instr(core_common_pkg::REM_OP, 1'b1, 1'b1),
          1'b1,
          1'b1
      },
      '{
          1'b1,
          OPCODE_OP_32,
          3'b111,
          7'b0000001,
          core_common_pkg::INSTR_DIV,
          make_div_instr(core_common_pkg::REM_OP, 1'b1, 1'b0),
          1'b1,
          1'b1
      },

      // Upper immediates mapped onto existing ALU datapath.
      '{
          1'b1,
          OPCODE_LUI,
          3'b000,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_ADD, 1'b0, 1'b0),
          1'b0,
          1'b1
      },
      '{
          1'b1,
          OPCODE_AUIPC,
          3'b000,
          7'b0000000,
          core_common_pkg::INSTR_ALU,
          make_alu_instr(core_common_pkg::ALU_ADD, 1'b0, 1'b0),
          1'b0,
          1'b1
      }
  };

  core_common_pkg::instr_word_t instr_word;
  logic [6:0] opcode, funct7;
  logic [2:0] funct3;
  common::creg_addr_t rd, rs1, rs2;
  logic matched;
  common::word_t imm_i, imm_s, imm_b, imm_u, imm_j;
  core_frontend_pkg::decode_packet_t nxt_decode_packet;
  core_frontend_pkg::fetch_packet_t fetch_packet;
  core_frontend_pkg::decode_packet_t decode_packet;
  core_common_pkg::br_packet_t ctrl_packet;
  logic can_update;
  logic flush;

  assign fetch_packet = core_frontend_pkg::fetch_packet_t'(fetch_packet_i.data);
  assign ctrl_packet = core_common_pkg::br_packet_t'(decode_packet_o.ctrl_data);
  assign flush = decode_packet_o.ctrl && !ctrl_packet.pred_correct;
  assign decode_packet_o.data = decode_packet;

  assign instr_word = fetch_packet.instr_word;
  assign opcode = instr_word[6:0];
  assign rd = instr_word[11:7];
  assign funct3 = instr_word[14:12];
  assign rs1 = instr_word[19:15];
  assign rs2 = instr_word[24:20];
  assign funct7 = instr_word[31:25];
  assign imm_i = XLEN'($signed(instr_word[31:20]));
  assign imm_s = XLEN'($signed({instr_word[31:25], instr_word[11:7]}));
  assign imm_b = XLEN'($signed({instr_word[31], instr_word[7], instr_word[30:25],
                                instr_word[11:8], 1'b0}));
  assign imm_u = {{32{instr_word[31]}}, instr_word[31:12], 12'b0};
  assign imm_j = XLEN'($signed({instr_word[31], instr_word[19:12], instr_word[20],
                                instr_word[30:21], 1'b0}));

  function automatic logic entry_matches(input decode_entry_t entry);
    logic check_funct3;
    logic check_funct7;
    logic funct7_matches;
    check_funct3 = !(opcode == OPCODE_LUI || opcode == OPCODE_AUIPC);
    check_funct7 =
    opcode == OPCODE_OP ||
    opcode == OPCODE_OP_32 ||
    ((opcode == OPCODE_OP_IMM || opcode == OPCODE_OP_IMM_32) &&
     (funct3 == 3'b001 || funct3 == 3'b101));
    funct7_matches = entry.funct7 == funct7;
    if (opcode == OPCODE_OP_IMM && (funct3 == 3'b001 || funct3 == 3'b101)) begin
      funct7_matches = entry.funct7[6:1] == funct7[6:1];
    end
    return entry.valid &&
    entry.opcode == opcode &&
    (!check_funct3 || entry.funct3 == funct3) &&
    (!check_funct7 || funct7_matches);
  endfunction

  always_comb begin : decode_driver
    can_update = !decode_packet_o.valid || decode_packet_o.consume;
    fetch_packet_i.consume = fetch_packet_i.valid && can_update;
    fetch_packet_i.ctrl = decode_packet_o.ctrl;
    fetch_packet_i.ctrl_data = decode_packet_o.ctrl_data;
    nxt_decode_packet = '{
        generic_instr: '{
            instr_type: core_common_pkg::INSTR_ALU,
            instr: make_alu_instr(core_common_pkg::ALU_NONE, 1'b0, 1'b0)
        },
        reg_path: '{
            src: '{rs1: rs1, rs2: rs2, use_rs2: 1'b0, imm: imm_i},
            dst: '{wen: 1'b0, rd: rd}
        },
        instr_word: instr_word,
        pc: fetch_packet.pc
    };
    matched = 1'b0;

    for (int i = 0; i < DECODE_TABLE_SIZE; i++) begin
      if (!matched && entry_matches(DECODE_TABLE[i])) begin
        nxt_decode_packet.generic_instr = '{
            instr_type: DECODE_TABLE[i].instr_type,
            instr: DECODE_TABLE[i].instr
        };
        nxt_decode_packet.reg_path.src.use_rs2 = DECODE_TABLE[i].use_rs2;
        nxt_decode_packet.reg_path.dst.wen = DECODE_TABLE[i].dst_wen;
        matched = 1'b1;
      end
    end

    if (opcode == OPCODE_JAL) begin
      nxt_decode_packet.generic_instr = '{
          instr_type: core_common_pkg::INSTR_BR,
          instr: make_jmp_instr(1'b1)
      };
      nxt_decode_packet.reg_path.src = '{rs1: '0, rs2: '0, use_rs2: 1'b0, imm: imm_j};
      nxt_decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
      nxt_decode_packet.generic_instr.instr.br_instr.pred_info = fetch_packet.pred_info;
      matched = 1'b1;
    end else if (opcode == OPCODE_JALR && funct3 == 3'b000) begin
      nxt_decode_packet.generic_instr = '{
          instr_type: core_common_pkg::INSTR_BR,
          instr: make_jmp_instr(1'b0)
      };
      nxt_decode_packet.reg_path.src = '{rs1: rs1, rs2: '0, use_rs2: 1'b0, imm: imm_i};
      nxt_decode_packet.reg_path.dst = '{wen: rd != '0, rd: rd};
      nxt_decode_packet.generic_instr.instr.br_instr.pred_info = fetch_packet.pred_info;
      matched = 1'b1;
    end else if (instr_word == TEST_END_INSTR) begin
      nxt_decode_packet.generic_instr = '{
          instr_type: core_common_pkg::INSTR_ALU,
          instr: make_alu_instr(core_common_pkg::ALU_NONE, 1'b0, 1'b0)
      };
      nxt_decode_packet.reg_path.src = '{rs1: '0, rs2: '0, use_rs2: 1'b0, imm: '0};
      nxt_decode_packet.reg_path.dst = '{wen: 1'b0, rd: '0};
      matched = 1'b1;
    end else if (opcode == OPCODE_LUI) begin
      nxt_decode_packet.reg_path.src.rs1 = '0;
      nxt_decode_packet.reg_path.src.imm = imm_u;
    end else if (opcode == OPCODE_AUIPC) begin
      nxt_decode_packet.reg_path.src.rs1 = '0;
      nxt_decode_packet.reg_path.src.imm = fetch_packet.pc + imm_u;
    end else if (opcode == OPCODE_OP_IMM || opcode == OPCODE_OP_IMM_32) begin
      nxt_decode_packet.reg_path.src.imm = imm_i;
    end else if (opcode == OPCODE_LOAD) begin
      nxt_decode_packet.reg_path.src.imm = imm_i;
    end else if (opcode == OPCODE_STORE) begin
      nxt_decode_packet.reg_path.src.imm = imm_s;
    end else if (opcode == OPCODE_BRANCH) begin
      nxt_decode_packet.reg_path.src.imm = imm_b;
      nxt_decode_packet.generic_instr.instr.br_instr.pred_info = fetch_packet.pred_info;
    end
  end

  always_ff @(posedge clk_i) begin : decode_packet_driver
    if (rst_i || flush) begin
      decode_packet_o.valid <= 1'b0;
      decode_packet <= '0;
    end else begin
      if (can_update) begin
        decode_packet_o.valid <= fetch_packet_i.valid;
        if (!fetch_packet_i.valid) decode_packet <= '0;
      end
      if (can_update && fetch_packet_i.valid) begin
        decode_packet <= nxt_decode_packet;
        if (!matched)
          $warning(
              "Unsupported instruction: pc=%h instr=%h opcode=%b funct3=%b funct7=%b",
              fetch_packet.pc,
              instr_word,
              opcode,
              funct3,
              funct7
          );
      end
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("instr_decode", $sformatf(
                           "rst_i=%0b decode_valid=%0b decode_ack=%0b fetch_valid=%0b fetch_ack=%0b ctrl=%0b flush=%0b can_update=%0b matched=%0b pc=%016h instr=%08h type=%0d rd_wen=%0b rd=%0d rs1=%0d rs2=%0d use_rs2=%0b imm=%016h\n",
                           rst_i,
                           decode_packet_o.valid,
                           decode_packet_o.consume,
                           fetch_packet_i.valid,
                           fetch_packet_i.consume,
                           decode_packet_o.ctrl,
                           flush,
                           can_update,
                           matched,
                           decode_packet.pc,
                           decode_packet.instr_word,
                           decode_packet.generic_instr.instr_type,
                           decode_packet.reg_path.dst.wen,
                           decode_packet.reg_path.dst.rd,
                           decode_packet.reg_path.src.rs1,
                           decode_packet.reg_path.src.rs2,
                           decode_packet.reg_path.src.use_rs2,
                           decode_packet.reg_path.src.imm
                           ));
  end

endmodule

`endif
