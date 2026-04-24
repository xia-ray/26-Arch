`ifndef __LOG_SVH
`define __LOG_SVH

`ifdef VERILATOR
`ifndef LOG_ENABLED
`define LOG_ENABLED 0
`endif

/**
 * CPU Snapshot Logging
 * fd: file descriptor (reserved for compatibility)
 * cycle: current cycle count
 * msg: pre-formatted message string (e.g. $sformatf(...))
 *
 * Appends to `current_cycle_log`, which is expected to exist in the caller.
 */
`define CPU_LOG(fd, cycle, msg) \
    if (`LOG_ENABLED) current_cycle_log = {current_cycle_log, $sformatf("[Cycle %0d] %s", cycle, msg)};

/**
 * CPU Snapshot Logging without cycle prefix.
 * Useful when the caller already builds the cycle-stamped log line.
 */
`define CPU_LOG_RAW(fd, msg) \
    if (`LOG_ENABLED && fd != 0) $fwrite(fd, "%s", msg);

/**
 * Unit Event Logging
 * unit: unit name string
 * msg: pre-formatted message string
 */
`define UNIT_LOG(unit, msg) \
    if (`LOG_ENABLED) $display("[%s] %s", unit, msg);

`else

`define CPU_LOG(fd, cycle, msg)
`define CPU_LOG_RAW(fd, msg)
`define UNIT_LOG(unit, msg)

`endif

`endif
