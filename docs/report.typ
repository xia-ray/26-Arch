#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture (H)\nLab+ Report",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 实验

= 项目总览与核心设计理念

#figure(
  image(width: 100%, "asset/pipeline.png"),
  caption: [流水线 CPU 架构总览图]
) <architecture_overview>

== 设计理念

=== Units & Registers (Manager vs. Worker)
在流水线架构中，模块被严格划分为存储状态的时序逻辑“寄存器（Registers）”与执行纯组合逻辑的“计算单元（Units）”。Registers 仅负责在 `clk` 边沿锁存和传递 0/1 状态，而 Units（如 IDU、LSU）充当纯组合逻辑计算器，反映寄存器的当前状态。这种架构上的高度隔离让硬件调试变得极为直观可控。

=== Data & Operation (操作与数据分离)
如前文重构思路所述，本设计强迫所有流水段完全依赖于 IDU 发出的 Operation Struct。下游的执行单元（Worker）不再包含任何用于猜测指令意图的冗余控制逻辑，只需提取所需的数据（Data），并严格按照总线传入的规则（Operation）进行底层算术或访存。这种模式实现了指令控制与数据通路的深度解耦。

=== Exception Handling (防御性与安全降级)
本项目的代码遵行 Correct by Construction 原则，CPU 必须为任何未知的非法输入做好准备。当任何一个 Unit 遇到不支持的操作或发生异常时，它*必须*输出一个合法的“有效空指令（VALID NOP）”并附带异常标志传递下去，而不是在原地产生未定义行为或导致仿真器崩溃。这些异常标志会随着数据流向下传递，只会在流水线的最后阶段（Write-back 提交时）才决定是否触发中止（Abort）。这确保了流水线的脏数据或预测错误路径在被冲刷前，绝不会污染整个机器的架构状态。

== 日志分析工具

作为整个项目长期使用的调试基础设施，CPU 提供了周期级日志输出。日志记录 PC、各级流水寄存器、forward/hazard 状态、分支重定向、trap suppress 信号和提交信息，使得问题可以按周期回放，而不是只依赖最终的 Difftest 报错。

`log/` 目录下提供了配套分析脚本，例如 `to_perfetto_stages.py`、`to_perfetto_instructions.py` 和 `cpu_state_perfetto.py`。这些脚本可以把文本日志转换为 Perfetto 时间线，从而直观看到每条指令经过 IF/ID/EX/LS/WB 的过程、流水线何时停顿或冲刷，以及异常/中断相关信号何时生效。

这个日志系统并不只服务于 Lab5/6；从早期的数据相关、分支冲刷，到后续 CSR、异常、MMU 和中断调试，都可以复用同一套时间线分析方法。
