#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture\nLab5&6 Report",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 实验要求

Lab5 与 Lab6 的目标是在前序五级流水线 CPU 和 Lab4 CSR 支持的基础上，进一步补齐 RISC-V 特权体系、虚拟内存与异步事件处理能力。

- Lab5: 支持 `ecall`。CPU 需要根据当前特权级生成对应 cause，并跳转到 trap handler。
- Lab5: 支持 `mret`。CPU 需要从 `mepc` 返回，并恢复 `mstatus.MPP/MPIE/MIE` 等状态。
- Lab5: 支持 MMU。CPU 需要在 `satp.mode = Sv39` 且当前访问需要翻译时完成页表遍历、权限检查、TLB 缓存和 page fault 抛出。
- Lab6: 支持中断。CPU 需要维护 `mip/mie`、`sip/sie`、`mideleg` 等 CSR，识别 software/timer/external interrupt，并在精确边界进入 M 态或 S 态中断处理程序。
- 本报告暂不包含 Vivado 仿真和上板测试结果。

= 添加新功能

== 特权模式

实现了`M`,`S`,`U`三种特权模式，具体模式转换如下：

#figure(
  image(width: 100%, "asset/privilege_mode.png"),
  caption: [Privilege Mode Transition]
)

当前特权级由 `csr_file` 维护，复位后进入 `PRIV_M`。`MRET/SRET` 不被当作普通跳转，而是由 IDU 译码成 `exc_op_t`，再由 Exception Unit 和 CSR 文件共同完成 PC 重定向与状态恢复。

trap 发生时，CSR 文件保存异常 PC、cause 与 tval，并把当前特权级压入 `mstatus.mpp` 或 `mstatus.spp`；异常返回时，再从 `mstatus` 恢复先前特权级和中断使能位。这样做可以保证特权级变化只发生在提交边界，而不是在流水线前部提前生效。

== 异常处理

=== 异常抛出

本项目对异常处理的设计机制相当于对先前的 Error Pill 进行拓展。
在原先的设计中，每个逻辑单元（IFU, IDU, ..., WBU）都有一个异常输出信号`eout`传递给下一个流水线寄存器。
为了实现 RISC-V 的异常处理，我们将这个信号扩展为一个含有异常信息的结构体 `exc_t`：
```sv
typedef struct packed {
  logic present;
  word_t cause;
  word_t val;
} exc_t;
```

不同流水级只负责发现自己能确定的异常。ID 阶段负责非法指令、`ECALL`、`EBREAK` 与异常返回译码；LS 阶段负责访存未对齐；MMU 负责页错误。异常一旦出现，后续阶段会把对应指令降级为不会写寄存器、不会写 CSR、不会访存的有效空操作，但异常信息本身继续沿流水线前进，直到提交边界。

LSU 则优先传递 MMU 返回的 page fault；如果当前访存地址没有按访问宽度对齐，则生成 load/store address misaligned。

=== 触发Trap

接下来便是实现异常处理的重点部分：*Exception Unit的设计*

#figure(
  image("asset/exc_logic.png", height: 100%),
  caption: [Exception Unit Design]
)

为了保证异常的正确处理，我们使用了 Early Suppress/Late Commit 的设计思路：
  异常一旦到达EXU的输出，就必定会经过一定周期数到达流水线尾部，无论分支跳转或是还未实现的分支预测情况下。巧合的是，整个流水线中只有EXU后的LSU和WBU会对硬件状态进行操作。所以只需让Exception Unit对在EXU后的流水线寄存器进行监控就可以完全地捕捉所有异常。并且为了防止异常指令后的指令影响硬件状态，我们在发现异常指令后立刻Suppress前面的所有流水线寄存器（Early Suppress）。并且为了确保异常指令的位置，我们在异常指令流出WBU后才触发Trap（Late Commit）。（详见遇到的问题1）

核心逻辑如下：EX/LS 后发现异常时只 suppress 前级；只有异常到达 WB/Commit 边界，才真正写 trap CSR 并重定向 PC。

```sv
if (wb_eout.present) begin
  suppress_til_wbu = 1'b1;
  trap = 1'b1;
end else if (exc_op.ret) begin
  suppress_til_wbu = 1'b1;
  ret = 1'b1;
end else if (ls_eout.present) begin
  suppress_til_lsu = 1'b1;
end else if (ex_eout.present) begin
  suppress_til_exu = 1'b1;
end
```

trap 目的特权级由委托逻辑决定。若当前异常来自 S/U 态且 `medeleg[cause]` 置位，则进入 S 态并跳转到 `stvec`；否则进入 M 态并跳转到 `mtvec`。`MRET/SRET` 的返回地址分别来自 `mepc/sepc`。

== MMU

Lab5 中新增的 MMU 位于 CPU 核心和原有存储总线之间，对 IFU 的取指请求和 LSU 的数据请求提供统一的地址翻译服务。顶层 MMU 被拆成 frontend 与 backend 两部分：frontend 负责请求仲裁、TLB 命中、权限检查和异常生成；backend 负责页表遍历和物理内存访问。

#figure(
  image("asset/mmu.png"),
  caption: [MMU Architecture]
)

当前实现只在需要时启用地址翻译：取指地址在当前特权级不是 M 态且 `satp.mode = Sv39` 时翻译；数据地址还额外考虑 `mstatus.mprv`，即访存使用 `mstatus.mpp` 指定的有效特权级。

```sv
assign data_priv = csr_bus.mstatus.mprv ? priv_t'(csr_bus.mstatus.mpp) :
                                          csr_bus.priv;

assign translate_instr = (csr_bus.priv != PRIV_M) &&
                         (csr_bus.satp.mode == SATP_MODE_SV39);
assign translate_data = (data_priv != PRIV_M) &&
                        (csr_bus.satp.mode == SATP_MODE_SV39);
```

frontend 对同一周期出现的请求采用数据访存优先策略。若不需要翻译，则直接把虚拟地址作为物理地址访问；若 TLB 命中，则直接访问物理内存；若 TLB 未命中，则进入 `MMU_TRANSLATE` 状态等待 PTW 完成页表遍历。

```sv
if (!issue_translate) begin
  paddr <= issue_vaddr;
  state <= MMU_ACCESS;
end else if (tlb_hit) begin
  paddr <= tlb_paddr;
  state <= MMU_ACCESS;
end else begin
  state <= MMU_TRANSLATE;
end
```

权限检查包括 `X/R/W/U` 位、`MXR`、`SUM` 以及访问类型。若检查失败，MMU 根据访问类型生成 instruction page fault、load page fault 或 store page fault，并把出错虚拟地址填入 `tval`。

PTW 从 `satp.ppn` 指向的根页表开始，依次访问 Sv39 的 level 2、level 1、level 0 页表项。若遇到合法叶子项则生成物理地址和权限；若页表项无效、`W=1/R=0`、保留位非零、超级页低 PPN 不为 0，或走到 level 0 仍不是叶子项，则产生 page fault。

TLB 分为 I-TLB 与 D-TLB，各自缓存页表遍历得到的 PPN、权限和叶子层级。为了支持 1GiB/2MiB 超级页，TLB 命中比较会根据叶子层级只比较 VPN 的高位部分。

```sv
case (entry.state)
  TLBE_LEVEL2: return entry.vpn[26:18] == vpn[26:18];
  TLBE_LEVEL1: return entry.vpn[26:9] == vpn[26:9];
  default:     return entry.vpn == vpn;
endcase
```

== 中断

Lab6 在 Lab5 的同步异常框架上加入了异步中断。中断 pending 位来自 `mip`，使能位来自 `mie`，S 态可见的 `sip/sie` 则由 `mip/mie` 的对应子集派生。软件写 `sip/sie` 时也只修改底层 M 态 CSR 的对应位，避免同一中断状态出现两份物理存储。

中断选择由 `interrupt_signal` 模块完成。它先计算 M 态 pending 和 S 态 pending：未被 `mideleg` 委托的中断进入 M 态，被 `mideleg` 委托的中断进入 S 态。M 态中断需要当前不在 M 态，或 `mstatus.MIE` 置位；S 态中断需要当前不在 M 态，且当前在 U 态或 `sstatus.SIE` 置位。其选择逻辑可以概括为：

```sv
pending_m = csr_trap_rbus.mip & csr_trap_rbus.mie & ~csr_trap_rbus.mideleg;
pending_s = csr_trap_rbus.mip & csr_trap_rbus.mie & csr_trap_rbus.mideleg;

if (m_enabled && pending_m != 0)
  din = '{delegate: 1'b0, cause: irq_cause(select_irq(pending_m))};
else if (s_enabled && pending_s != 0)
  din = '{delegate: 1'b1, cause: irq_cause(select_irq(pending_s))};
```

中断 cause 的最高位置 1，以区分同步异常和异步中断。

Exception Unit 对中断采用与异常类似的提交边界策略。发现 `has_interrupt` 后先 suppress 到 EXU，等待流水线中已在提交路径上的指令排空；当被 suppress 的边界指令到达 WB 处时才真正触发 trap，并向 `interrupt_signal` 发送 `ack_interrupt`。这样可以避免中断在半条指令提交时打断架构状态。

```sv
if (has_interrupt) begin
  suppress_til_exu = 1'b1;
  if (wb_state.valid & wb_state.suppress) begin
    trap = 1'b1;
    ack_interrupt = 1'b1;
  end
end
```

== 代码重构

本次重构的重点是把五级流水从“数据一路传到底”整理成“每一级显式接收和产生 stage packet”。每个 stage packet 都包含当前指令的 PC、原始指令、控制操作、写回信息和异常状态。这样新增 `ecall`、`mret`、MMU page fault 与中断后，不需要为每种事件额外拉一套旁路控制线，而是让事件随着对应指令在流水线中自然流动。

- IF stage：负责向 MMU 发起取指请求，并把 instruction page fault 写入 `if_id` packet 的 `exc` 字段。
- ID stage：负责解码普通指令、CSR 指令和 SYSTEM 指令；`ECALL/EBREAK/illegal instruction` 在这里变成 `exc_t`，`MRET/SRET` 则变成 `exc_op_t`。
- EX stage：负责 ALU、分支和 CSR 操作数计算；若输入 packet 已经带有异常，则输出保持异常并压制后续副作用控制。
- LS stage：负责数据访存和 MMU 数据侧异常；load/store misaligned 和 page fault 会覆盖本级结果，并清空写回操作。
- WB/Commit stage：作为架构状态提交边界。只有到这里，异常才真正写入 CSR trap 状态并触发 PC 重定向。

异常状态的核心数据结构非常小，只有“是否存在、原因、附加值”三部分：

```sv
typedef struct packed {
  logic present;
  word_t cause;
  word_t val;
} exc_t;
```

各 stage 的处理规则也被统一成同一种模式：优先保留更早阶段已经发现的异常；如果本级发现新异常，则补上本级异常；只要 packet 带异常，写寄存器、写 CSR、访存等副作用控制都必须被清空。

```sv
final_exc = in.exc.present ? in.exc : stage_out.exc;
out = '{
  wb_op:  final_exc.present ? NOP_WB_OP  : in.wb_op,
  exc_op: final_exc.present ? NOP_EXC_OP : in.exc_op,
  exc:    final_exc,
  ...
};
```

这种组织让 Exception Unit 的职责变得很窄：它不需要知道异常最初来自 ID、LSU 还是 MMU，只需要监控后段流水寄存器中的 `exc.present`。EX/LS 后发现异常时先 suppress 前级，WB/Commit 看到异常时再写 CSR 并重定向 PC，从而实现精确异常。

CSR 文件则成为特权状态的唯一所有者。当前特权级、trap 写 CSR、`MRET/SRET` 更新 `mstatus`、`satp` 与 MMU 可见状态都从这里输出，避免多个模块同时修改同一份架构状态。MMU 和中断模块也按照同样原则拆分：MMU 的 frontend/backend/PTW/TLB 分别负责请求、物理总线、页表遍历和缓存；`interrupt_signal` 只负责 pending 选择和 cause 编码，真正的精确提交仍由 Exception Unit 完成。

== CPU日志分析

本项目在 Verilator 运行时会输出两类日志：程序运行时 log 和 CPU 周期级 log。
前者@terminal-logs 用于快速确认测试程序是否到达预期路径，例如 trap handler 是否打印了正确信息、是否最终 hit good trap；
后者@cpu-logs 保存在 `log/` 目录下，用于分析流水线内部状态。

#figure(
  ```log
...
[FWD] rs1 forwarding from EX_LS: reg 01 = 0000000080000510
[HDU] Stall due to CSR hazard. ex_ls.wcsr=1 ls_wb.wcsr=0
[HDU] Stall due to CSR hazard. ex_ls.wcsr=0 ls_wb.wcsr=1
[FWD] rs1 forwarding from EX_LS: reg 01 = 0000000080000520
[FWD] rs1 forwarding from EX_LS: reg 01 = 00000000800003cc
...
  ```,
  caption: [terminal logs]
)<terminal-logs>

#figure(
  ```log
[Cycle 0] ---------------------------------------------------- Snapshot ---
[Cycle 0] PC:	curr=0000000000000000	next=0000000000000000
[Cycle 0] IF-ID:	[0, 0]	pc=0000000000000000	instr=00000013
[Cycle 0] ID-EX:	[0, 0]	pc=0000000000000000	instr=00000013	rs1=00	rs2=000
[Cycle 0] EX-LS:	[0, 0]	pc=0000000000000000	instr=00000013	ls_addr=0000000000000000
[Cycle 0] LS-WB:	[0, 0]	pc=0000000000000000	instr=00000013	skip=1
[Cycle 0] WB-CMT:	[0, 0]	pc=0000000000000000	instr=00000013	wen=0	wdest=00
[Cycle 0] FU:	fwd1={0, 0000000000000000}	fwd2={0, 0000000000000000}
[Cycle 0] HDU:	stall_til_exu=0;	stall_til_lsu=0;	stall_til_wbu=0;
[Cycle 0] BU:	br=0	dst=0000000000000000
[Cycle 0] RSU:	rd_sig=0	rd_dst=0000000000000000
[Cycle 0] EXC:	suppress={0, 0, 0}	trap_dst=0000000000000000	take_trap=0
[Cycle 0] Stalls:	ex=0	ls=0	hdu=0
[Cycle 0] Flush:	br=0	trap=0
...
  ```,
  caption: [cpu logs]
)<cpu-logs>

CPU log 会按周期记录 PC、各级流水寄存器、forward/hazard 状态、分支重定向、trap suppress 信号和提交信息。对 Lab5/6 来说，最有用的是观察 `exc` 如何随 IF/ID/EX/LS/WB packet 传播，以及 Exception Unit 何时拉高 suppress、何时真正触发 trap。

`log/` 目录下还提供了面向 Perfetto 的转换脚本：

- `log/to_perfetto_stages.py`：把各流水级状态转换为 stage timeline。
- `log/to_perfetto_instructions.py`：把指令在流水线中的流动转换为 instruction timeline。
- `log/cpu_state_perfetto.py`：把 `cpu_state.log` 转换为更完整的 CPU 状态时间线。

在调试异常和中断时，这些可视化日志比单纯看终端输出更直观：可以确认异常标志是否停留在正确的指令上，suppress 是否冲刷了 younger instructions，trap PC 是否在 WB/Commit 边界后才改变，以及中断 acknowledge 是否发生在精确打断点。

#figure(
  image("asset/instr_trace.png"),
  caption: [CPU Trace]
)<cpu-trace>

#figure(
  image("asset/stage_trace.png"),
  caption: [Stage Trace]
)<stage-trace>

= 仿真&上板

== 上板

上板测试尚未完成。本报告不伪造板级现象、波形或性能数据；后续完成 Vivado bitstream 下载和板上程序运行后，可在本节补充串口输出、时钟频率、板级通过情况和可能的时序问题。

= 遇到的问题与解决方法

== 问题一：过早触发 Trap 会破坏精确异常

问题：如果在 Exception Unit 发现异常后就立刻触发 trap，可能会漏掉前面指令先抛出异常的情况。例如 `ECALL` 到达 EXU 后被监测到，如果此时立刻跳转到 trap handler，那么它之前尚未提交的访存指令可能还没有机会报告 page fault。

解决方法：异常一旦在 EX/LS 后被发现，只立即 suppress 更早流水级，阻止后续指令继续执行副作用；真正写 CSR 和重定向 PC 要等异常指令到达 WB/Commit 边界。这就是本设计中的 Early Suppress / Late Commit。

== 问题二：Trap 写 CSR 与普通 CSR 写存在优先级

问题：trap、异常返回和普通 CSR 指令都可能修改 `mstatus` 或相关 CSR。如果分散在多个模块写入，会产生难以分析的优先级冲突。

解决方法：把这些写入全部收敛到 `csr_file`。在一个时钟边沿内，优先级为 trap 写入最高，其次是 `MRET/SRET`，最后才是普通 CSR 指令写入。这样可以保证 trap 进入时保存的是提交边界上的真实状态，异常返回也不会被同周期普通 CSR 写覆盖。

== 问题三：Sv39 权限检查不能只看 PTE 的 R/W/X

问题：MMU 如果只检查 PTE 的 `r/w/x`，会忽略当前访问类型、当前特权级、PTE 的 `u` 位、`mstatus.sum` 和 `mstatus.mxr`。这会导致 S 态错误访问 U 页，或不能按 `MXR` 规则读取 execute-only 页。

解决方法：在 `mmu_frontend` 中集中实现权限检查。PTW 只返回叶子 PTE 的原始权限，最终是否允许访问由 frontend 按当前访问类型和特权状态统一判断。

== 问题四：超级页 TLB 命中比较不能使用完整 VPN

问题：Sv39 的 level 2 和 level 1 叶子项分别表示 1GiB 和 2MiB 超级页。如果 TLB 对所有项都比较完整 VPN，则同一超级页内的不同虚拟页会错误 miss。

解决方法：TLB entry 保存叶子层级 `state`，命中比较时 level 2 只比较 `vpn[26:18]`，level 1 比较 `vpn[26:9]`，普通 4KiB 页才比较完整 VPN。

== 问题五：中断不能像同步异常一样立即提交

问题：同步异常属于某一条具体指令，而中断是异步事件。如果 `has_interrupt` 一出现就立刻写 CSR 并跳转，可能会截断已经在流水线后段、即将提交的指令，导致 Difftest 看到的提交序列和架构状态不一致。

解决方法：中断进入 Exception Unit 后先 suppress 前级，等待流水线到达一个可精确打断的边界。只有当 suppress 标记到达 WB/Commit 附近时，才触发 trap 并 ack 中断槽中的事件。

= 性能测试

本架构在仿真环境下的核心性能指标如下：

#table(
  columns: 2,
  table.header([Architecture], [Pipeline]),
  [IPC (Lab1)], [0.214],
  [IPC (Lab1-Extra)], [0.035],
  [IPC (Lab2)], [0.152],
  [IPC (Lab3)], [0.174],
  [IPC (Lab3-Extra)], [0.110],
  [IPC (Lab4)], [0.153],
  [IPC (Lab5)], [0.107],
  [Critical Path Delay(ns)], [15.409],
  [Estimated Frequency(MHz)], [64.897],
)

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
