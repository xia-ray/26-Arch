#import "TypstTemplate/lib.typ": casual, secondary

#show: casual

#set document(
  title: "Computer Architecture Lab+ Report",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 项目目标

本项目实现了一个乱序执行的 `RV64IM` 处理器。设计重点放在现代超标量后端的核心机制上：寄存器重命名、推测执行、乱序发射、顺序提交、访存顺序维护以及分支恢复。为了控制工程复杂度，本设计暂时不包含 MMU、异常、中断、特权态以及 CSR 行为。

处理器主体使用 SystemVerilog 编写，主要通过仿真和 difftest 进行验证。项目中还加入了 CPU 日志和性能日志，用于在通过正确性测试之后继续分析性能瓶颈。

#figure(
  image("asset/architecture.svg", width: 92%),
  caption: [总体结构]
)

= 实现概览

处理器整体分为前端、后端和访存适配三个部分。

#table(
  columns: 3,
  table.header([Subsystem], [Main Modules], [Responsibility]),
  [Frontend],
  [`pc`, `branch_pred`, `icache`, `instr_fetch`, `instr_decode`, `fusion_queue`],
  [Predict and fetch instruction batches, decode them, optionally fuse simple instruction pairs, and pass compact ordered packets to the backend.],
  [Backend],
  [`dispatch`, `reg_alias_table`, `reorder_buffer`, `reg_read`, `issue_queue`, functional units, `completion_buffer`, `write_back`, `commit`, `load_store_queue`, `spec_ctrl`],
  [Rename, schedule, execute, recover, and commit instructions in program order.],
  [Memory],
  [`icache`, `dcache`, `mem_adapter`],
  [Serve instruction and data cache requests and arbitrate shared memory-bus access.]
)

前端各级与 dispatch 之间使用有序的指令批次。大多数功能单元路径则使用独立的 lane-valid 握手机制。当批次中的 lane 是紧凑且有序的，接口使用 `valid_cnt`/`consume_cnt`；当接口表达的是独立 lane 请求，并不隐含指令顺序时，才使用 valid mask。

== 前端

#figure(
  image("asset/frontend.svg", width: 88%),
  caption: [前端流水线与分支预测路径]
)

前端从 `pc` 模块开始。分支预测器接收下一批次的起始 PC，并返回：

- 预测连续批次中最后一条指令的下标；
- 该尾部 PC 是否命中已知分支；
- 该分支是否预测为跳转；
- 下一批次的起始 PC。

这个接口约定很重要：如果一个批次中已经发现后续位置存在分支，分支预测器不应该让取指单元继续取该分支之后的指令。`pc` 模块会将输出的 `pc_base` 对齐到 issue width，并提供有效 lane 的 mask。这样后续前端模块可以保持 lane 顺序，同时仍然支持重定向或非对齐起始 PC。

取指模块读取 I-cache line 并形成 fetch packet。译码模块将指令分类为内部指令格式，并将预测信息写入分支指令中，使后端在分支真正执行时可以检查原始预测是否正确。

融合队列是一个真实的缓冲区，指令在离开该缓冲区时才尝试融合。当前实现的融合模式是简单的两指令融合，包括：

- `lui/auipc + addi/addiw`
- `lui/auipc + load`
- `addi + load`
- `lui/auipc + jalr`

融合后的 packet 会携带 `fuse_cnt`，使 commit 和 difftest 可以知道一个内部操作代表了额外多少条架构指令。

== 分支预测

当前分支预测器包含：

- 直接映射 BTB；
- 每个 BTB entry 一个两位饱和计数器；
- 用于返回地址预测的 RAS。

BTB 会记录 entry 是否为 call 或 return。已解析且实际跳转的 call 会将 `origin + 4` 压入 RAS；已解析且实际跳转的 return 会弹出 RAS。当 BTB 命中并预测跳转，同时该 entry 被标记为 return 时，预测目标来自 RAS 栈顶，而不是 BTB 中保存的目标地址。

RAS 能提升间接 return 的预测效果，但它本身并不能解决主要 IPC 瓶颈。在当前 CoreMark 风格的日志中，RAS 进行了数万次预测，而解析出的分支总数约为七十万。BTB replacement 数量仍然较明显，因此下一步更有价值的分支预测优化可能是 2-way BTB 或更好的 PC hash。

#figure(
  image("asset/perf/branch_prediction.png", width: 95%),
  caption: [分支预测行为]
)

== 后端

#figure(
  image("asset/backend.svg", width: 95%),
  caption: [后端数据通路]
)

Dispatch 从融合队列接收紧凑的指令批次。它为指令分配 ROB entry，从 RAT 获取目的物理寄存器，为访存指令分配 LSQ entry，并为分支之后的指令分配推测 tag。

后端使用的主要结构如下：

#table(
  columns: 3,
  table.header([Structure], [State Stored], [Purpose]),
  [RAT],
  [Architectural-to-physical register mapping and free list],
  [Renames destination registers and recovers mappings after branch flushes.],
  [ROB],
  [Program-order instruction metadata, completion state, commit information, destination data],
  [Keeps precise in-order commit while allowing execution to finish out of order.],
  [Issue Queue],
  [Ready bits, source data, issue packet, speculative mask],
  [Holds renamed instructions until operands and a target functional-unit lane are available.],
  [LSQ],
  [Load/store order, address/data readiness, forwarding state, commit state],
  [Maintains memory ordering and performs store commit separately from store address generation.],
  [Completion Buffer],
  [Valid-bit pool of functional-unit completion packets],
  [Decouples functional units from writeback and avoids a single monolithic common data bus.]
)

当前 issue path 有意在 issue queue 到功能单元之间保留寄存器。之前尝试过将选择逻辑完全组合化，虽然减少了一个寄存器边界，但显著恶化了时序。因此设计保留显式的 IQ-to-FU 请求寄存器。这也是本项目中反复出现的权衡：减少流水级数可能会让组合关键路径变长，反而降低实际可达到频率。

== 寄存器重命名与提交

RAT 会为每个目的架构寄存器分配新的物理寄存器。旧的物理寄存器地址会保存在 ROB entry 中，直到该指令提交后才释放。这样可以较容易地维护精确架构状态和分支恢复。

Commit 单元支持每周期提交多条指令。它读取 ROB head group，如果遇到未完成或仍处于推测状态的 entry 就会停止；如果遇到 store，还会等待该 store 安全发送到 D-cache。Commit 会写入架构寄存器状态，并通过多 lane free 接口释放旧物理寄存器。

== 推测与恢复

推测控制器使用 mask 追踪活跃的分支推测状态。Dispatch 发现分支时会推进推测状态；分支执行单元随后发出 branch packet，其中包含：

- 预测是否正确；
- 实际是否跳转；
- 实际目标地址；
- 该分支产生的推测 mask。

如果预测正确，控制器会确认该分支，并从年轻指令上清除对应的推测 mask。如果预测错误，控制器会 flush 受影响的推测状态，并恢复 RAT、ROB tail 和 LSQ tail 的快照。随后前端被重定向到真实目标地址。

== Load/Store 执行

Load/store 执行被拆成两部分：

- `addr_gen` 在 register read 之后接收被选择的 LS 指令，并在需要时更新 LSQ entry 中的有效地址和 store data。
- `lsu` 从 LSQ 接收已经准备好的访存操作，并执行 store-to-load forwarding 或 D-cache 访问。

Store 的实际内存写入发生在 commit 阶段，而不是地址生成阶段。这样可以保证内存副作用按程序顺序发生，并避免错误路径 store 修改内存。

当旧 store 的字节覆盖和地址匹配条件满足时，LSQ 可以将 store data 转发给更年轻的 load。当前的 hazard 策略较保守：store 按顺序执行；load 只有在 LSQ 拥有足够信息确认不存在旧访存 hazard 时才允许乱序执行。

#figure(
  image("asset/perf/load_store_queue.png", width: 95%),
  caption: [Load/store queue 占用与活动]
)

== 功能单元

后端包含 ALU、乘法器、除法器、分支单元、地址生成单元和 LSU。乘法器和除法器是迭代单元，其中乘法器每周期处理的位数可配置。功能单元将 completion packet 写入 completion buffer。Writeback 从 completion buffer 消费完成 packet，更新 ROB 完成状态，写物理寄存器文件，并发出用于唤醒等待指令的 bypass 信息。

#figure(
  image("asset/perf/backend_busy.png", width: 95%),
  caption: [功能单元忙碌情况]
)

= 性能观测

项目中的日志包会输出两类数据：

- 用于逐指令调试的 CPU log；
- 用于统计计数器、占用率、stall、分支行为和模块活跃度的 perf log。

绘图脚本会将累计计数器转换为区间速率和平均占用值。这一点很重要，因为单点瞬时占用可能误导判断：一个模块在采样瞬间看起来为空，但可能在整个采样区间内大部分时间都很忙。

下面的图使用 CoreMark 中一个代表性阶段，截取周期 `1,816,000` 到 `3,632,000`。完整日志包含五个重复阶段，裁剪后图像更易读，同时仍能反映稳态行为。瓶颈表中的主要数字来自完整运行日志。

#figure(
  image("asset/perf/throughput.png", width: 95%),
  caption: [吞吐率与提交行为]
)

#figure(
  image("asset/perf/frontend_supply.png", width: 95%),
  caption: [前端供给]
)

#figure(
  image("asset/perf/rob_occupancy.png", width: 95%),
  caption: [ROB 占用率]
)

== 当前观察到的瓶颈

最新的 CoreMark 风格运行大致表现如下：

#table(
  columns: 3,
  table.header([Metric], [Observed Value], [Interpretation]),
  [Committed instructions],
  [`3,607,989` / `9,080,000` cycles],
  [IPC is about `0.40` for this run; nearby runs have been around `0.38` to `0.40`.],
  [No-commit cycles],
  [`6,425,705`],
  [Most cycles do not commit an instruction.],
  [ROB head incomplete],
  [`6,108,237`],
  [The dominant commit blocker is the ROB head not being complete.],
  [Issue queue `rs1` wait],
  [`61,710,631` entry-cycles],
  [Operand readiness, especially source 1, dominates issue-queue waiting.],
  [BTB replacements],
  [`82,077` / `693,993` updates],
  [BTB conflicts are still significant, but not the only bottleneck.],
  [RAS predictions],
  [`61,174`],
  [Return prediction is active but affects only a subset of all branches.]
)

#figure(
  image("asset/perf/commit_blockers.png", width: 95%),
  caption: [提交阻塞原因]
)

#figure(
  image("asset/perf/issue_queue.png", width: 95%),
  caption: [Issue queue 占用与活动]
)

#figure(
  image("asset/perf/issue_wait_causes.png", width: 95%),
  caption: [Issue queue 等待原因]
)

最重要的结论是：单纯改进分支预测很难显著提高 IPC。分支预测当然重要，BTB replacement 也说明仍有优化空间；但更强的信号来自后端依赖延迟：许多指令已经进入 issue queue，却在等待源操作数 ready；同时提交端也经常被最老未完成指令阻塞。

可能的后续优化方向包括：

- 降低 producer-to-consumer wakeup latency；
- 改进 bypass 覆盖范围和时序；
- 在时序仍可接受的前提下提高有效 ROB/issue queue 容量；
- 将 BTB 改为组相联，或使用更好的 index hash；
- 只有在确认 LSQ/D-cache stall 主导目标 benchmark 后，再优先优化访存延迟。

== 指令融合结果

指令融合已经实现并计数，但当前模式在 CoreMark 中触发频率不高。在日志中，总融合次数相对总提交指令数较低。这说明继续增加融合模式本身不一定能解决 IPC 问题，除非新增模式能覆盖目标 workload 中非常常见的编译器习惯用法。

#figure(
  image("asset/perf/fusion.png", width: 85%),
  caption: [指令融合次数]
)

= 时序与综合记录

本项目经历了多次由时序反馈驱动的修改。一些看起来可以降低延迟的微结构想法，实际会拉长组合路径，因此被撤回或重新加上寄存器。例如：

- 保留 IQ-to-FU 路径中的真实寄存器，而不是将 issue select 完全组合化；
- 将 D-cache hit response 注册化，以断开 LSQ/LSU/D-cache/ROB 之间的长路径；
- 调整 completion buffer 组织方式，降低控制与并行插入逻辑的延迟；
- 简化 LSQ hazard tracking，减少对访存顺序状态的大范围扫描。

当前设计并不是专门为 FPGA 映射优化的，但综合时序报告很适合作为组合复杂度的参考。目标并不是完美适配开发板，而是借助综合反馈避免无意中构造出由跨模块组合链主导的关键路径。

= 验证

CPU 主要通过以下方式调试和验证：

- 针对 ALU、load/store、branch 和 M-extension 行为的 directed lab tests；
- difftest 提交检查；
- CoreMark 风格和 AES 风格 workload；
- CPU event log；
- 性能计数器和性能图；
- probe assembly test：在大量 NOP 之间插入一条真实指令，用于估计各阶段停留周期。

#figure(
  image("asset/perf/probe_stage_cycles.png", width: 95%),
  caption: [Probe 指令在各阶段的停留时间]
)

= 结论

本项目已经实现了乱序 `RV64IM` CPU 的主要组成部分：前端预测与取指、译码、融合缓冲、寄存器重命名、ROB、统一 issue queue、拆分 load/store 处理、多功能单元、completion buffer、writeback 和顺序提交。

相比最初报告中的描述，当前设计在功能上已经完整许多。但测得的 IPC 也说明：正确性并不等于吞吐率。当前瓶颈主要集中在后端操作数 ready 延迟和 ROB-head completion。分支预测也通过 RAS 得到改善，但下一步更高价值的优化应集中在 wakeup/issue/commit 流程以及降低 BTB 冲突，而不仅仅是继续增加预测器功能。

== 实验结果
#table(
  columns: 4,
  table.header([], [], [5-Stage Pipeline], [OoO Design]),
  table.cell(rowspan: 2)[Lab1],
  [IPC], [0.272], [*0.353*],
  [Runtime (s)], [*5.061e-4*], [1.390e-3],
  table.cell(rowspan: 2)[Lab1\ Extra],
  [IPC], [0.036], [*0.148*],
  [Runtime (s)], [1.219e-2], [*6.627e-3*],
  table.cell(rowspan: 2)[Lab2],
  [IPC], [0.203], [*0.352*],
  [Runtime (s)], [*1.355e-3*], [2.783e-3],
  table.cell(rowspan: 2)[Lab3],
  [IPC], [0.209], [*0.433*],
  [Runtime (s)], [*2.852e-2*], [8.582e-2],
  table.cell(rowspan: 2)[Lab3\ Extra],
  [IPC], [0.125], [*0.278*],
  [Runtime (s)], [*6.965e-3*], [1.947e-2],
  table.cell(rowspan: 2)[Coremark],
  [IPC], [\\], [0.398],
  [Runtime (s)], [\\], [6.714e-1],
  table.cell(rowspan: 2)[Coremark\ w M-extension],
  [IPC], [\\], [0.397],
  [Runtime (s)], [\\], [2.715e-1],
  table.cell(colspan: 2)[Critical Path Delay (ns)], [*4.8*], [29.9]
)
