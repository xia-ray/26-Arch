`ifndef __LOG_SVH
`define __LOG_SVH

`ifdef VERILATOR

/**
 * CPU Snapshot Logging
 * fd: file descriptor
 * cycle: current cycle count
 * msg: pre-formatted message string (e.g. $sformatf(...))
 */
`define CPU_LOG(fd, cycle, msg) \
    if (fd != 0) $fwrite(fd, "[Cycle %0d] %s", cycle, msg);

/**
 * Unit Event Logging
 * unit: unit name string
 * msg: pre-formatted message string
 */
`define UNIT_LOG(unit, msg) \
    $display("[%s] %s", unit, msg);

`else

`define CPU_LOG(fd, cycle, msg)
`define UNIT_LOG(unit, msg)

`endif

`endif
