`ifndef CORE_CORE_LOG_PKG_SV
`define CORE_CORE_LOG_PKG_SV

package core_log_pkg;

  localparam logic ENABLE_LOG = 1'b0;
  localparam logic ENABLE_PERF_LOG = 1'b1;
  localparam int unsigned PERF_LOG_CYCLE = 1000;

  function automatic void simtime_log(input string tag, input string msg);
    if (!ENABLE_LOG) return;
`ifndef SYNTHESIS
    $display("[%0t] [%s] %s", $time, tag, msg);
`endif
  endfunction

  int log_file;
  int perf_log_file;

  function automatic void file_log(input string tag, input string msg);
    if (!ENABLE_LOG) return;
`ifndef SYNTHESIS
    if (log_file == 0) begin
      /* verilator lint_off BLKSEQ */
      log_file = $fopen("./log/cpu_log.log", "w");
      if (log_file == 0) log_file = $fopen("./cpu_log.log", "w");
      /* verilator lint_on BLKSEQ */
    end
    if (log_file != 0) $fwrite(log_file, "[%0t] [%s] %s", $time, tag, msg);
`endif
  endfunction

  function automatic void perf_log(input string tag, input string msg);
    if (!ENABLE_PERF_LOG) return;
`ifndef SYNTHESIS
    if (PERF_LOG_CYCLE == 0 || $time % 64'(PERF_LOG_CYCLE) != 0) return;
    if (perf_log_file == 0) begin
      /* verilator lint_off BLKSEQ */
      perf_log_file = $fopen("./log/perf_log.log", "w");
      if (perf_log_file == 0) perf_log_file = $fopen("./perf_log.log", "w");
      /* verilator lint_on BLKSEQ */
    end
    if (perf_log_file != 0) $fwrite(perf_log_file, "[%0t] [%s] %s", $time, tag, msg);
`endif
  endfunction

endpackage
;

`endif
