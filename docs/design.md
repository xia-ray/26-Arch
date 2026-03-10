# RISC-V CPU Core Design

This file stores the current architecture design of the cpu core.

```mermaid
graph TD

subgraph IO
  clk
  reset
  subgraph ibus
    ireq
    iresp
  end
  subgraph dbus
    dreq
    dresp
  end
end

clk --> IFU
ibus --> IFU
subgraph IFU["Instruction Fetch Unit"]
  good
  instr
  stall
end

clk --> IDU
instr --> IDU
good --> IDU
subgraph IDU["Instruction Decode Unit"]
  fmt
  imm
  rs1
  rs2
  funct3
  funct7
end

clk --> RF
subgraph RF["Register File"]
  r_bus1
  r_bus2
  w_bus
end

clk --> EXU
IDU --> EXU
subgraph EXU["Execution Unit"]
  alu
end

dbus --> LSU
subgraph LSU["Load/Store Unit"]
end
subgraph WBU["Write Back Unit"]
end

```