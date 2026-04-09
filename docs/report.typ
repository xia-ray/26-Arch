#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture\nLab5&6 Report",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 实验要求

= 添加新功能

== 异常处理

=== 异常抛出

本项目对异常处理的设计机制相当于对先前的 Error Pill 进行拓展。
在原先的设计中，每个逻辑单元（IFU, IDU, ..., WBU）都有一个异常输出信号`eout`传递给下一个流水线寄存器。
为了实现RISC-V的异常处理，我们将这个信号扩展为一个含有异常信息的结构体`except_t`：
```sv
typedef struct {
  logic present;
  word_t cause;
  word_t val;
} except_t;
```

=== 触发Trap

接下来便是实现异常处理的重点部分：*Exception Unit的设计*

#figure(
  image("asset/pipeline.png"),
  caption: [Exception Unit Design]
)

为了保证异常的正确处理，我们使用了Early Flush/Late Commit的设计思路：
  异常一旦到达EXU的输出，就必定会经过一定周期数到达流水线尾部，无论分支跳转或是还未实现的分支预测情况下。巧合的是，整个流水线中只有EXU后的LSU和WBU会对硬件状态进行操作。所以只需让Exception Unit对在EXU后的流水线寄存器进行监控就可以完全地捕捉所有异常。并且为了防止异常指令后的指令影响硬件状态，我们在发现异常指令后立刻flush前面的所有流水线寄存器（Early Flush）。并且为了确保异常指令的位置，我们在异常指令流出WBU后才触发Trap（Late Commit）。（详见遇到的问题1）

= 遇到的问题与解决方法

1.
  / 问题: 如果在Exception Unit发现异常后就立刻触发Trap，可能会漏掉前面指令先抛出异常的情况。E.g. ...
  / 解决方法: 在异常指令到达流水线尾部才处罚Trap。

= 性能测试

本架构在仿真环境下的核心性能指标如下（开启动态访存延迟）：

#table(
  columns: 2,
  [*Architecture*], [Pipeline],
  [*IPC (Lab1)*], [],
  [*IPC (Lab1-Extra)*], [],
  [*IPC (Lab2)*], [],
  [*IPC (Lab3)*], [],
  [*IPC (Lab3-Extra)*], [],
  [*Critical Path Delay(ns)*], [],
  [*Estimated Frequency(MHz)*], [],
)

= 项目总览与核心设计理念

#figure(
  image(height: 70%, "asset/pipeline.png"),
  caption: [流水线 CPU 架构总览图]
) <architecture_overview>

== 设计理念

=== Units & Registers (Manager vs. Worker)
在流水线架构中，模块被严格划分为存储状态的时序逻辑“寄存器（Registers）”与执行纯组合逻辑的“计算单元（Units）”。Registers 仅负责在 `clk` 边沿锁存和传递 0/1 状态，而 Units（如 IDU、LSU）充当纯组合逻辑计算器，反映寄存器的当前状态。这种架构上的高度隔离让硬件调试变得极为直观可控。

=== Data & Operation (操作与数据分离)
如前文重构思路所述，本设计强迫所有流水段完全依赖于 IDU 发出的 Operation Struct。下游的执行单元（Worker）不再包含任何用于猜测指令意图的冗余控制逻辑，只需提取所需的数据（Data），并严格按照总线传入的规则（Operation）进行底层算术或访存。这种模式实现了指令控制与数据通路的深度解耦。

=== Exception Handling (防御性与安全降级)
本项目的代码遵行 Correct by Construction 原则，CPU 必须为任何未知的非法输入做好准备。当任何一个 Unit 遇到不支持的操作或发生异常时，它*必须*输出一个合法的“有效空指令（VALID NOP）”并附带异常标志传递下去，而不是在原地产生未定义行为或导致仿真器崩溃。这些异常标志会随着数据流向下传递，只会在流水线的最后阶段（Write-back 提交时）才决定是否触发中止（Abort）。这确保了流水线的脏数据或预测错误路径在被冲刷前，绝不会污染整个机器的架构状态。