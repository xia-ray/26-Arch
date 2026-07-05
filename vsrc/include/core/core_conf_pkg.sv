`ifndef CORE_CONF_PKG_SV
`define CORE_CONF_PKG_SV

function automatic bit static_assert(input bit expr);
  if (!expr) $fatal(1, "static assert failed");
  else return 1;
endfunction

package core_conf_pkg;

  /* Issue Width */
  parameter int ISSUE_LOG_WIDTH = 1;
  parameter int ISSUE_WIDTH = 1 << ISSUE_LOG_WIDTH;

  /* Branch Prediction */
  parameter int BR_PRED_BTB_LOG_SIZE = 5;
  parameter int BR_PRED_BTB_SIZE = 1 << BR_PRED_BTB_LOG_SIZE;
  parameter int BR_PRED_RAS_LOG_SIZE = 3;
  parameter int BR_PRED_RAS_SIZE = 1 << BR_PRED_RAS_LOG_SIZE;

  /* Fusion Queue */
  parameter int FUSION_QUEUE_LOG_SIZE = 2;
  parameter int FUSION_QUEUE_SIZE = 1 << FUSION_QUEUE_LOG_SIZE;
  parameter bit FUSION_LUI_ADDI_ENABLE = 1'b1;
  parameter bit FUSION_AUIPC_ADDI_ENABLE = 1'b1;
  parameter bit FUSION_LUI_ADDIW_ENABLE = 1'b1;
  parameter bit FUSION_AUIPC_ADDIW_ENABLE = 1'b1;
  parameter bit FUSION_LUI_LOAD_ENABLE = 1'b1;
  parameter bit FUSION_AUIPC_LOAD_ENABLE = 1'b1;
  parameter bit FUSION_ADDI_LOAD_ENABLE = 1'b1;
  parameter bit FUSION_LUI_JALR_ENABLE = 1'b1;
  parameter bit FUSION_AUIPC_JALR_ENABLE = 1'b1;

  /* Reorder buffer */
  parameter int ROB_LOG_SIZE = 5;
  parameter int ROB_SIZE = 1 << ROB_LOG_SIZE;

  /* Issue queue */
  parameter int ISSUE_QUEUE_LOG_SIZE = 4;
  parameter int ISSUE_QUEUE_SIZE = 1 << ISSUE_QUEUE_LOG_SIZE;

  /* Physical register file */
  parameter int PREG_LOG_SIZE = 6;
  parameter int PREG_SIZE = 1 << PREG_LOG_SIZE;

  /* Functional units */
  parameter int ALU_LOG_CNT = 1;
  parameter int ALU_CNT = 1 << ALU_LOG_CNT;
  parameter int MUL_LOG_CNT = 1;
  parameter int MUL_CNT = 1 << MUL_LOG_CNT;
  // number of cycles a multiplication takes
  parameter int MUL_CYCLE_LOG_CNT = 4;
  parameter int MUL_CYCLE_CNT = 1 << MUL_CYCLE_LOG_CNT;
  parameter int DIV_LOG_CNT = 1;
  parameter int DIV_CNT = 1 << DIV_LOG_CNT;
  parameter int BRU_LOG_CNT = 0;
  parameter int BRU_CNT = 1 << BRU_LOG_CNT;
  parameter int LSU_LOG_CNT = 0;
  parameter int LSU_CNT = 1 << LSU_LOG_CNT;

  /* Completion Buffer */
  parameter int COMPLETION_BUFFER_LOG_SIZE = 3;
  parameter int COMPLETION_BUFFER_SIZE = 1 << COMPLETION_BUFFER_LOG_SIZE;

  /* Load Store Queue */
  parameter int LSQ_LOG_SIZE = 4;
  parameter int LSQ_SIZE = 1 << LSQ_LOG_SIZE;
  parameter bit LSQ_FORWARD_ENABLE = 1'b1;

  /* Data Cache */
  parameter int DCACHE_ASSOC_LOG_SIZE = 1;
  parameter int DCACHE_ASSOC_SIZE = 1 << DCACHE_ASSOC_LOG_SIZE;
  parameter int DCACHE_SET_LOG_CNT = 5;
  parameter int DCACHE_SET_CNT = 1 << DCACHE_SET_LOG_CNT;
  parameter int DCACHE_LINE_SIZE = 8;
  bit dcache_assert = static_assert(
    8 /* Memory Bus Width */ >= DCACHE_LINE_SIZE &&
    DCACHE_LINE_SIZE >= 8 /* Max Store Size */
  );

  /* Instruction Cache */
  parameter int ICACHE_ASSOC_LOG_SIZE = 1;
  parameter int ICACHE_ASSOC_SIZE = 1 << ICACHE_ASSOC_LOG_SIZE;
  parameter int ICACHE_SET_LOG_CNT = 5;
  parameter int ICACHE_SET_CNT = 1 << ICACHE_SET_LOG_CNT;
  parameter int ICACHE_LINE_SIZE = 8;
  bit icache_assert = static_assert(
    8 /* Memory Bus Width */ >= ICACHE_LINE_SIZE &&
    ICACHE_LINE_SIZE >= 4 * ISSUE_WIDTH
  );

  /* Speculative Execution */
  parameter int SPEC_EXEC_LOG_DEPTH = 3;
  parameter int SPEC_EXEC_DEPTH = 1 << SPEC_EXEC_LOG_DEPTH;

endpackage

`endif
