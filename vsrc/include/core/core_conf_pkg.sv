`ifndef CORE_CONF_PKG_SV
`define CORE_CONF_PKG_SV

package core_conf_pkg;

  /* Fusion Queue */
  parameter int FUSION_BUFFER_LOG_SIZE = 2;
  parameter int FUSION_BUFFER_SIZE = 1 << FUSION_BUFFER_LOG_SIZE;

  /* Branch Prediction */
  parameter int BR_PRED_BTB_LOG_SIZE = 4;
  parameter int BR_PRED_BTB_SIZE = 1 << BR_PRED_BTB_LOG_SIZE;

  /* Reorder buffer */
  parameter int ROB_LOG_SIZE = 3;
  parameter int ROB_SIZE = 1 << ROB_LOG_SIZE;

  /* Issue queue */
  parameter int ISSUE_QUEUE_LOG_SIZE = 3;
  parameter int ISSUE_QUEUE_SIZE = 1 << ISSUE_QUEUE_LOG_SIZE;

  /* Physical register file */
  parameter int PREG_LOG_SIZE = 6;
  parameter int PREG_SIZE = 1 << PREG_LOG_SIZE;

  /* Functional units */
  parameter int ALU_LOG_CNT = 0;
  parameter int ALU_CNT = 1 << ALU_LOG_CNT;
  parameter int MUL_LOG_CNT = 2;
  parameter int MUL_CNT = 1 << MUL_LOG_CNT;
  parameter int DIV_LOG_CNT = 2;
  parameter int DIV_CNT = 1 << DIV_LOG_CNT;
  parameter int BRU_LOG_CNT = 0;
  parameter int BRU_CNT = 1 << BRU_LOG_CNT;
  parameter int LSU_LOG_CNT = 0;
  parameter int LSU_CNT = 1 << LSU_LOG_CNT;

  /* Completion Buffer */
  parameter int COMPLETION_BUFFER_LOG_SIZE = 3;
  parameter int COMPLETION_BUFFER_SIZE = 1 << COMPLETION_BUFFER_LOG_SIZE;

  /* Load Store Queue */
  parameter int LSQ_LOG_SIZE = 3;
  parameter int LSQ_SIZE = 1 << LSQ_LOG_SIZE;
  parameter bit LSQ_FORWARD_ENABLE = 1'b1;

  /* Data Cache */
  parameter int DCACHE_LOG_SIZE = 6;
  parameter int DCACHE_SIZE = 1 << DCACHE_LOG_SIZE;
  parameter int DCACHE_ASSOC_LOG_SIZE = 1;
  parameter int DCACHE_ASSOC_SIZE = 1 << DCACHE_ASSOC_LOG_SIZE;
  parameter int DCACHE_SET_LOG_SIZE = DCACHE_LOG_SIZE - DCACHE_ASSOC_LOG_SIZE;
  parameter int DCACHE_SET_SIZE = 1 << DCACHE_SET_LOG_SIZE;

  /* Instruction Cache */
  parameter int ICACHE_LOG_SIZE = 6;
  parameter int ICACHE_SIZE = 1 << ICACHE_LOG_SIZE;
  parameter int ICACHE_ASSOC_LOG_SIZE = 1;
  parameter int ICACHE_ASSOC_SIZE = 1 << ICACHE_ASSOC_LOG_SIZE;
  parameter int ICACHE_SET_LOG_SIZE = ICACHE_LOG_SIZE - ICACHE_ASSOC_LOG_SIZE;
  parameter int ICACHE_SET_SIZE = 1 << ICACHE_SET_LOG_SIZE;
  parameter int ICACHE_HIT_LATENCY = 1;

  /* Speculative Execution */
  parameter int SPEC_EXEC_LOG_DEPTH = 1;
  parameter int SPEC_EXEC_DEPTH = 1 << SPEC_EXEC_LOG_DEPTH;

endpackage

`endif
