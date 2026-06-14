`ifndef CORE_CORE_LOG_PKG_SV
`define CORE_CORE_LOG_PKG_SV

package core_log_pkg;

  localparam logic ENABLE_LOG = 1'b1;

  function automatic void simtime_log(input string tag, input string msg);
    if (!ENABLE_LOG) return;
`ifndef SYNTHESIS
    $display("[%0t] [%s] %s", $time, tag, msg);
`endif
  endfunction

  int log_file;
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

endpackage
;

`endif
