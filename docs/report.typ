#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture\nLab2 Report",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 实验要求

= 添加新功能：

// Some State Diagrams

= 遇到的问题与解决方法

= 性能测试

#table(
  columns: 4,
  table.header(
    [Archtecture],
    [IPC \ (Lab3 / Lab3-Extra)],
    [Critical Path Delay (ns)],
    [Estimated Freq (MHz)]
  ),
  [Pipeline], [0.407 / 0.166], [13.759], [72.6],
)

= 项目总览与核心设计理念

#figure(
  image(height: 90%, "pipeline.svg"),
  caption: [流水线 CPU 架构总览图]
)

== 设计理念

=== Units & Registers (Manager vs. Worker)
在流水线架构中，模块被严格划分为存储状态的时序逻辑“寄存器（Registers）”与执行纯组合逻辑的“计算单元（Units）”。Registers 仅负责在 `clk` 边沿锁存和传递 0/1 状态，而 Units（如 IDU、LSU）充当纯组合逻辑计算器，反映寄存器的当前状态。这种结构让调试变得极为可控。

=== Data & Operation (操作与数据分离)

如前文重构思路所述，设计强迫所有流水段依赖于 IDU 发出的 Operation Struct。下游的执行单元不再自行猜测指令意图，只需提取所需的数据（Data），并按照传入的规则（Operation）进行运算或访存。这种模式实现了指令控制与数据通路的深度解耦。

=== Exception Handling (防御性与安全降级)

项目的代码遵行 Corrct by Construction 原则，
CPU 必须为任何未知的非法输入做好准备。当任何一个 Unit 遇到不支持的操作或异常时，它*必须*输出一个合法的“有效 NOP（VALID NOP）”并附带异常标志传递下去，而不是在原地导致仿真崩溃。这些异常标志只会在流水线的最后阶段（Write-back 提交时）才决定是否触发中止（Abort）。这确保了流水线的脏数据或预测错误路径不会破坏整个机器的架构状态。

