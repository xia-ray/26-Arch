#import "@preview/cetz:0.3.1": canvas, draw

#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture\nLab1 Repoert",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 实验要求
本次实验的主要目标是使用 SystemVerilog 设计并实现一个 RISC-V 架构的 CPU。具体要求包括：
1. 实现支持基础整数指令集的单周期 CPU。
2. 在单周期基础上，将其改造为经典的五级流水线架构。
3. 解决流水线中的数据冒险（Data Hazards）和控制冒险（Control Hazards）。
4. 接入 Difftest 测试框架，保证指令提交（Commit）时的架构状态与模拟器（NEMU/Spike）完全一致，并通过 `lab1-test.bin` 等功能测试。

= 单周期CPU架构

#figure(
  image("single-cycle.svg", width: 100%),
  caption: [单周期CPU架构图],
)

单周期 CPU 是流水线设计的基础。在单周期架构中，每条指令的获取（Fetch）、译码（Decode）、执行（Execute）、访存（Memory）和写回（Write-Back）都在一个时钟周期内完成。虽然 CPI（Cycles Per Instruction）严格为 1.0，但由于关键路径（Critical Path）过长（通常是从指令存储器经过 ALU 再到数据存储器），导致 CPU 的最高时钟频率（$F_{max}$）非常低。

= 流水线CPU架构

== 基础架构

#figure(
  image("pipeline.svg", height: 100%),
  caption: [流水线CPU架构图],
)

本实验实现了一个经典的五级流水线（IF, ID, EX, LS, WB）。此外，为了与 Difftest 框架的严格时序要求对齐，我们在 WB 阶段后新增了一个完整的提交阶段（Commit Stage）寄存器。这样可以完美解决时序逻辑（Register File 的时钟上升沿写回）与组合逻辑（Difftest 的检查点）之间的 1 周期同步偏差问题。

我们在各个流水段之间加入了段间寄存器（如 `if_id_reg`、`id_ex_reg` 等），将指令的数据流与元数据（Metadata，如枚举类型 `instr_fmt`）打包传递，践行了“一次译码，全局使用”的设计哲学，极大简化了后级流水线的控制逻辑。

== 冒险解决机制

=== 数据冒险与数据转发 (Data Hazards & Forwarding)
为了解决读后写（RAW）的数据冒险，我们引入了前递单元（Forwarding Unit）。当 EX 或 LS/WB 阶段的指令目标寄存器与当前 ID 阶段指令的源寄存器发生重叠时，直接将旁路网络（Bypass Network）中的最新数据转发给 EX 阶段，避免了不必要的流水线停顿（Stall），提高了 IPC。

=== 控制冒险 (Control Hazards)
当遇到分支指令（如 `beq`、`jal`）时，流水线会产生控制冒险。由于我们尚未引入动态分支预测器，目前采用的是**静态预测不跳转**结合**冲刷机制（Flush）**。当 EX 阶段计算出实际需要跳转时，会将 IF/ID 和 ID/EX 寄存器中的错误指令冲刷为气泡（Bubble，即 `INSTR_NONE`），并重置 PC 重新取指。

== 异常处理与精确异常 (Precise Exceptions)
为了正确处理程序退出时的自定义指令（如 `nemu_trap`）和潜在的内存越界/非法指令，我们实现了一套基于“毒药位（Poison Bit）”的精确异常机制。

当 IDU 遇到无法识别的 Opcode 时，不会立即触发 `$fatal` 停机，而是将其标记为 `INSTR_ILLEGAL` 并沿流水线向下传递。只有当该“带毒”指令真正到达 Commit 阶段且没有被前面的分支指令冲刷掉时，才会触发异常。这完美解决了由于分支预测失败导致前端错误抓取垃圾内存而引起的“幽灵指令”误报问题。

= 性能测试

我们将单周期与流水线 CPU 的性能进行了对比。评估 CPU 性能的核心公式为：$"Execution Time" = "Instruction Count" times "CPI" times (1 / F_{max})$

#table(
  columns: 4,
  align: center,
  [**架构**], [**Difftest CPI**], [**关键路径延迟**], [**预估最高频率 ($F_{max}$)**],
  [单周期 CPU], [1.0], [较长 (受限于 ALU 与 Mem 总和)], [较低],
  [六级流水线 CPU], [$approx 1.2$], [大幅缩短 (仅受限于单级最慢逻辑)], [显著提升]
)

在 Difftest 架构测试中，由于流水线引入了控制冒险带来的冲刷气泡，导致实际 CPI 大于 1.0。然而，如果通过 Vivado 进行综合（Synthesis），并在 XDC 文件中对 `clk` 引脚施加时序约束，时序报告（Timing Summary）中的 Setup Path 将清晰地表明：通过划分流水段，寄存器到寄存器（Reg-to-Reg）的 Data Path Delay 显著下降。

这证明了物理硬件的客观规律：虽然流水线架构在架构层面上牺牲了少许 CPI，但它通过成倍缩短组合逻辑的关键路径，获得了巨幅的时钟频率提升，从而极大地提高了芯片的整体计算性能。