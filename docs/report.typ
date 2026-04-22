#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture\nLab4 Report",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 实验要求

本次 Lab4 的目标是在现有五级流水 CPU 上增加 CSR 指令与 CSR 寄存器支持，并通过 `make test-lab4` 对应测试。根据实验要求，至少需要实现 `CSRRW`、`CSRRS`、`CSRRC`、`CSRRWI`、`CSRRSI`、`CSRRCI` 六条 CSR 读写指令，以及 `mstatus`、`mtvec`、`mip`、`mie`、`mscratch`、`mcause`、`mtval`、`mepc`、`mcycle`、`mhartid`、`satp` 等 CSR 的读写与 Difftest 连接。

与 Lab3 相比，本次实验的核心变化不在于新增一条执行通路，而是在原有流水线中补入一套与通用寄存器并行的 CSR 数据通路，并在控制上处理 CSR 的特殊语义。CSR 指令既要把旧 CSR 值写回整数寄存器，又要把更新后的新值写回 CSR 文件；同时 CSR 不参与普通转发，因此还必须补充相关冒险处理逻辑。

本实现不仅完成了实验要求中的 M 态 CSR，还额外实现了 `sstatus`、`stvec`、`sscratch`、`sepc`、`scause`、`stval`、`sie`、`sip`、`medeleg`、`mideleg`、`pmpcfg0`、`pmpaddr0` 等寄存器，作为 bonus 功能的扩展。

= 添加新功能

== CSR 指令译码与控制信号扩展

Lab3 的译码结果主要围绕整数运算、访存与分支展开。到了 Lab4，`instr_decode_unit` 需要识别 `opcode = 7'b1110011` 的 SYSTEM 指令，并进一步依据 `funct3` 区分六种 CSR 操作。在实现上，我沿用了现有“数据与操作分离”的组织方式，没有为 CSR 单独设计一套旁路执行单元，而是仅在流水寄存器中增加 CSR 所需的最小控制信息：

- `ex_op.use_csr`：指示 EX 阶段将第二操作数切换为 CSR 读出值。
- `wb_op.wcsr`：指示 WB 阶段是否真的向 CSR 文件写回。
- `wb_op.csrd`：保存目标 CSR 地址，供最终写回使用。

CSR 指令的一个关键点是“读旧值，写新值”。因此在本设计中，整数寄存器写回值与 CSR 写回值被显式拆开：前者始终是旧 CSR 值，后者则是 ALU 计算得到的新 CSR 值。这样可以保证 CSR 指令在不破坏原有流水结构的前提下，精确符合 RISC-V 语义。

对于 `CSRRS/CSRRC` 与其立即数版本，代码中也处理了 `rs1/zimm == 0` 时“只读不写”的特殊规则：此时仍然读取旧 CSR 值并写回 `rd`，但禁止对 CSR 文件产生写请求。

```sv
out.wb_op.csrd = in.instr[31:20];
out.rs2 = in.instr[31:20]; // csr address
out.ex_op.use_csr = 1'b1;

if (funct3[2]) begin // imm
  out.ex_op.use_imm = 1'b1;
  out.imm = {59'b0, rs1}; // zero extend
  out.rs1 = '0;           // no reg file read
end else begin // reg
  out.ex_op.use_imm = 1'b0;
end

/* If it is an RS or RC instruction, and rs1/zimm is 0,
  DO NOT write to the CSR. */
out.wb_op.wcsr = (funct3[1:0] == 2'b01) ? 1'b1 : (rs1 != 5'b0);

case (funct3[1:0])
  2'b01: out.ex_op.alu_op.op = ARITH_SRC1; // RW
  2'b10: out.ex_op.alu_op.op = ARITH_OR;   // RS
  2'b11: out.ex_op.alu_op.op = ARITH_ANDN; // RC
  default: except = 1'b1;
endcase
```

== CSR 数据通路与写回路径

为了支持 CSR 的“读旧值到 `rd`、写新值到 CSR”双目标语义，本次实验对 Lab3 的执行与写回通路做了三项关键修改。

第一，`data_resolve_unit` 在原有寄存器堆读口之外增加了一组 CSR 只读总线。对于普通指令，`data1/data2` 仍来自 `rs1/rs2` 或 `pc/imm`；对于 CSR 指令，则改为“`data1 = rs1 或 zimm`，`data2 = csrdata`”。这样同一个 ALU 就可以直接复用来完成三种 CSR 运算：

- `CSRRW/CSRRWI`：把 `data1` 直接透传为新 CSR 值；
- `CSRRS/CSRRSI`：计算 `csr | src`；
- `CSRRC/CSRRCI`：计算 `csr & ~src`。

第二，`execution_unit` 输出被拆成 `wb_data_rf` 与 `wb_data_csr` 两路。`wb_data_rf` 保存写回整数寄存器的数据，对 CSR 指令来说即旧 CSR 值；`wb_data_csr` 保存写回 CSR 文件的数据，即 ALU 的计算结果。

第三，`write_back_unit` 在原有寄存器堆写口之外增加 `csrwbus_req`，把 CSR 写入统一延后到 WB 阶段完成。这样设计的优点是结构清晰：CSR 更新与普通寄存器写回在同一提交时刻发生，便于与现有流水级边界保持一致。

#figure(
  image("asset/pipeline.png"),
  caption: [CSR DataPath]
)

```sv
always_comb begin: csrbus_driver
  csrbus_req.addr = rs2;
  csrdata = csrbus_resp.data;
end

always_comb begin: resolve_logic
  if (!use_csr) begin
    data1 = use_pc ? pc : rdata1;
    data2 = use_imm ? imm : rdata2;
  end else begin
    data1 = use_imm ? imm : rdata1;
    data2 = csrdata;
  end
end
```

```sv
// execution_unit.sv
out.wb_data_rf = in.ex_op.use_csr ? csrdata : alu_res;
out.wb_data_csr = alu_res;

// write_back_unit.sv
rwbus_req.en = in.wb_op.rd != '0;
rwbus_req.data = in.wb_data_rf;
rwbus_req.addr = in.wb_op.rd;

csrwbus_req.en = in.wb_op.wcsr;
csrwbus_req.data = in.wb_data_csr;
csrwbus_req.addr = in.wb_op.csrd;
```

== CSR 文件与寄存器掩码

本次实验新增了独立的 `csr_file` 模块，负责管理所有 CSR 的组合读与时序写。该模块的实现思路与整数寄存器堆类似，但针对 CSR 的规范要求增加了掩码与派生寄存器处理。

在读路径上，`csr_file` 通过 `rbus_req.addr` 组合输出对应 CSR 的当前值；在写路径上，仅在时钟上升沿且 `wbus_req.en` 为真时更新目标寄存器。当前实现中，`mcycle` 被设计为每周期自动加一的周期计数器，并可通过读口直接暴露其值；`mhartid` 始终固定为 0，用于单核场景下的 Difftest `coreid` 连接。

CSR 与通用寄存器最显著的不同在于“不是每一位都可写”。为此，我将掩码常量统一整理在 `vsrc/include/csr.sv` 中，例如：

- `MSTATUS_MASK` 约束 `mstatus` 的可写位；
- `MIP_MASK` 约束 `mip` 的可写位；
- `MTVEC_MASK` 约束 `mtvec/stvec` 的合法格式；
- `SSTATUS_MASK` 则用于从 `mstatus` 中抽取 `sstatus` 子集。

代码中 `sstatus` 没有独立物理存储，而是通过 `assign sstatus = word_t'(mstatus) & SSTATUS_MASK` 由 `mstatus` 派生；写 `sstatus` 时也只会修改 `mstatus` 中对应的子字段。这种实现方式完全符合手册中“`sstatus` 是 `mstatus` 子集”的定义。

#figure(
  image("asset/csr-dependency.svg"),
  caption: [CSR Register Dependency]
)

```sv
parameter u12 CSR_MIE = 12'h304;
parameter u12 CSR_MIP = 12'h344;
parameter u12 CSR_MTVEC = 12'h305;
parameter u12 CSR_MSTATUS = 12'h300;
parameter u12 CSR_MSCRATCH = 12'h340;
parameter u12 CSR_MEPC = 12'h341;
parameter u12 CSR_SATP = 12'h180;
parameter u12 CSR_MCAUSE = 12'h342;
parameter u12 CSR_MCYCLE = 12'hb00;
parameter u12 CSR_MTVAL = 12'h343;
parameter u12 CSR_STVEC = 12'h105;
parameter u12 CSR_SSTATUS = 12'h100;

parameter u64 MSTATUS_MASK = 64'h7e79bb;
parameter u64 SSTATUS_MASK = 64'h800000030001e000;
parameter u64 MIP_MASK = 64'h333;
parameter u64 MTVEC_MASK = ~(64'h2);
```

```sv
assign sstatus = word_t'(mstatus) & SSTATUS_MASK;

always_ff @(posedge clk) begin: wbus_driver
  if (rst) begin
    mstatus <= '0;
    mtvec   <= 64'b0;
    mie     <= 64'b0;
    mip     <= 64'b0;
  end else begin
    mcycle <= mcycle + 64'd1;
    if (wbus_req.en) begin
      case (wbus_req.addr)
        CSR_MTVEC:   mtvec <= wbus_req.data & MTVEC_MASK;
        CSR_MIP:     mip <= wbus_req.data & MIP_MASK;
        CSR_MSTATUS: mstatus <= mstatus_t'(wbus_req.data & MSTATUS_MASK);
        CSR_SSTATUS: mstatus <= mstatus_t'((word_t'(mstatus) & ~SSTATUS_MASK) |
                                           (wbus_req.data & SSTATUS_MASK));
        default:     ;
      endcase
    end
  end
end
```

== 流水线冒险处理：CSR 不转发，只阻塞

实验文档特别强调：CSR 虽然也是一种“寄存器”，但不应沿用通用寄存器的转发策略，而应在写回期间刷新或阻塞流水线，避免后续指令在旧 CSR 状态下继续执行。

本实现采用的策略是：

- 在 `forward_unit` 中显式排除 CSR 场景，`rs2` 的转发仅在 `!use_csr` 时生效；
- 新增 `hazard_detection_unit`，统一处理普通 load-use 冒险与 CSR 冒险；
- 当 LSU/WB 阶段存在待提交的 CSR 写入时，直接拉高 `hdu_stall`，阻止前级继续推进。

这样做的结果是，任何依赖 CSR 新值的后续指令都必须等到 CSR 真正在 WB 阶段完成提交后，才会再次进入 EX 阶段读取 CSR 文件。虽然这种方法牺牲了一点性能，但控制代价低、行为清晰，而且与实验要求“CSR 不应转发”保持一致。

与 Lab3 相比，这也是本次实验中最重要的结构性变化之一：原本主要承担数据旁路职责的前递逻辑被“瘦身”，而冒险检测被单独抽成 HDU，使 CSR 相关停顿与普通 load-use 停顿统一在一处处理，结构上更清楚。

#figure(
  image("asset/csr-execution.svg"),
  caption: [CSR Instruction Execution]
)

```sv
// forward_unit.sv
if (ls_in.wb_op.rd != '0
    & !ex_in.ex_op.use_csr
    & ex_in.rs2[4:0] == ls_in.wb_op.rd) begin
  fwd2.overwrite = 1'b1;
  fwd2.data = ls_in.wb_data_rf;
end

// hazard_detection_unit.sv
if (ls_in.wb_op.rd != '0
  & !ex_in.ex_op.use_csr
  & ex_in.rs2[4:0] == ls_in.wb_op.rd
  & ls_in.ls_op.ls_type == LS_LOAD) begin
  stall = 1'b1;
end

if (ls_in.wb_op.wcsr | wb_in.wb_op.wcsr) stall = 1'b1;
```

== Difftest 与调试接口连接

为了让 Difftest 正确观察到 CSR 状态，本次实验将 `core.sv` 中多个提交接口的 `coreid` 统一改为 `csr_inst.mhartid[7:0]`，从而满足实验文档对 `mhartid` 的要求。

此外，`DifftestCSRState` 已连接到本实现中的主要 M 态 CSR，包括 `mstatus`、`mepc`、`mtval`、`mtvec`、`mcause`、`satp`、`mip`、`mie`、`mscratch` 等。这样一来，参考模型就可以在指令提交时同步检查 CSR 状态是否一致。对于本次实验尚未真正触发的异常返回与特权切换机制，相关 CSR 目前更多体现为“状态寄存器与接口完备性”的支撑作用。

== 本次 Lab4 的 CSR 寄存器作用简述

这里简要概括本次实现中比较重要的 CSR 含义，也作为 bonus 内容的一部分：

- `mstatus`：机器态全局状态寄存器，保存中断使能、特权级相关状态位等；
- `mtvec`：异常/中断入口基地址；
- `mepc`：记录异常返回地址；
- `mcause`：记录异常或中断原因；
- `mtval`：记录与异常相关的附加信息；
- `mie` / `mip`：分别表示中断使能位与挂起位；
- `mscratch`：供机器态软件保存上下文的暂存寄存器；
- `mcycle`：累计 CPU 时钟周期数；
- `mhartid`：硬件线程编号，本实验固定为 0；
- `satp`：页表与地址转换相关控制寄存器；
- `sstatus` / `sie` / `sip` 等：Supervisor 模式下可见的状态或中断子集寄存器。

= 遇到的问题与解决方法

== 问题一：CSR 指令需要同时更新两个目标

最初如果直接沿用 Lab3 的单一 `wb_data` 设计，会遇到一个语义冲突：CSR 指令既要把“旧 CSR 值”写回 `rd`，又要把“新 CSR 值”写回 CSR 文件，这两个值并不相同。

解决方法是将写回数据一分为二：`wb_data_rf` 用于整数寄存器，`wb_data_csr` 用于 CSR 文件。这样 ALU 输出不再直接等同于寄存器堆写回值，而是根据指令类型进行分流，彻底消除了数据语义混淆。

== 问题二：CSR 不能走普通转发

如果简单地把 CSR 当成另一类普通寄存器并加入转发路径，那么后续指令可能会在 CSR 尚未真正提交时观察到不一致状态，这与实验要求冲突。

解决方法是明确区分“可旁路的 GPR 相关数据冒险”和“必须等待提交的 CSR 状态冒险”。在实现上，前者继续交由 `forward_unit` 处理，后者由新增的 `hazard_detection_unit` 统一阻塞。这样一来，设计意图非常明确，也更利于后续扩展异常/中断功能。

== 问题三：部分 CSR 不是全位可写

CSR 的坑点之一在于很多寄存器只允许修改其中部分位，若直接整寄存器覆盖写回，会与参考模型不一致。

解决方法是在 `csr.sv` 中集中定义 mask，并在 `csr_file` 写入时显式按位过滤。对于 `sstatus` 这类逻辑子寄存器，则不单独存储，而是统一映射到 `mstatus` 的相应字段。这既减少了重复状态，也保证了读写行为与规范一致。

== 问题四：Difftest 需要看到真实 CSR 状态

CSR 做对并不代表 Difftest 一定能过，如果提交接口没有把 CSR 与 `coreid` 正确连接出去，仍然会在对拍时失败。

解决方法是在 `core.sv` 中统一调整 Difftest 接口连接，把 `coreid` 接到 `mhartid[7:0]`，并将关键 CSR 暴露给 `DifftestCSRState`。这样在调试时可以快速定位问题究竟来自执行逻辑、CSR 文件还是对拍接口本身。


= 项目总览与核心设计理念

#figure(
  image(height: 70%, "asset/pipeline.png"),
  caption: [流水线 CPU 架构总览图]
) <architecture_overview>

本项目实现的是一个基于 RISC-V 的五级流水线 CPU。整体上由取指、译码、执行、访存、写回五个阶段串联而成，并以流水寄存器作为唯一的阶段边界。Lab1-Lab4 的工作并不是反复推翻重做，而是在这套骨架上持续增量扩展：先建立可工作的流水框架，再补充乘除法、前递与停顿机制，最后在 Lab4 引入 CSR 与特权相关状态。

从模块划分上看，顶层 `core.sv` 负责把多个功能模块装配成一台完整处理器：

- `pc` 与 `instr_fetch_unit` 负责程序计数器维护与指令获取；
- `instr_decode_unit` 负责将原始指令翻译为统一的操作描述；
- `execution_unit` 负责算术逻辑、乘除法以及分支目标计算；
- `load_store_unit` 负责访存请求生成与访存结果整理；
- `write_back_unit` 负责把结果提交到整数寄存器堆和 CSR 文件；
- `forward_unit`、`hazard_detection_unit` 与 `branch_unit` 共同负责流水线控制。

这样的组织方式使项目具有比较强的可扩展性。每个阶段都尽量只处理当前阶段必须完成的事情，而复杂控制则通过结构化总线在阶段之间传递，避免某个模块既做译码、又做执行、还要偷偷决定写回策略。

== 总体架构

整个 CPU 采用标准五级流水：

- IF：依据当前 `pc` 从指令存储器取指，并接收来自分支单元的重定向；
- ID：解析指令格式，生成 `ex_op`、`ls_op`、`wb_op` 等控制结构；
- EX：完成整数 ALU、乘除法、分支比较、CSR 运算与地址计算；
- LS：完成加载/存储请求，处理访存对齐后的数据搬运；
- WB：统一完成对寄存器堆和 CSR 文件的提交。

流水线阶段之间通过泛型化的 `pipeline_register` 隔离。每个阶段只观察上一级寄存器输出，并在当前周期内生成下一级寄存器输入。这种结构让 flush、stall 与异常位传递都保持统一，也使调试时可以直接按阶段追踪状态。

== 设计理念

=== Units & Registers (Manager vs. Worker)
在流水线架构中，模块被严格划分为存储状态的时序逻辑“寄存器（Registers）”与执行纯组合逻辑的“计算单元（Units）”。Registers 仅负责在 `clk` 边沿锁存和传递 0/1 状态，而 Units（如 IDU、LSU）充当纯组合逻辑计算器，反映寄存器的当前状态。这种架构上的高度隔离让硬件调试变得极为直观可控。

=== Data & Operation (操作与数据分离)
如前文重构思路所述，本设计强迫所有流水段完全依赖于 IDU 发出的 Operation Struct。下游的执行单元（Worker）不再包含任何用于猜测指令意图的冗余控制逻辑，只需提取所需的数据（Data），并严格按照总线传入的规则（Operation）进行底层算术或访存。这种模式实现了指令控制与数据通路的深度解耦。

=== Exception Handling (防御性与安全降级)
本项目的代码遵行 Correct by Construction 原则，CPU 必须为任何未知的非法输入做好准备。当任何一个 Unit 遇到不支持的操作或发生异常时，它*必须*输出一个合法的“有效空指令（VALID NOP）”并附带异常标志传递下去，而不是在原地产生未定义行为或导致仿真器崩溃。这些异常标志会随着数据流向下传递，只会在流水线的最后阶段（Write-back 提交时）才决定是否触发中止（Abort）。这确保了流水线的脏数据或预测错误路径在被冲刷前，绝不会污染整个机器的架构状态。

== 关键控制模块

除了主数据通路外，本项目的另一个重点是控制通路的清晰拆分。当前版本中，较关键的控制模块主要有三类：

- `forward_unit`：解决大多数 GPR 数据相关，使结果尽量不因等待写回而停顿；
- `hazard_detection_unit`：处理无法通过前递消解的 load-use 与 CSR 冒险；
- `branch_unit` 与分支信号槽：完成跳转决策、PC 重定向与前级冲刷。

其中一个值得强调的点是：本项目并没有把所有控制都硬塞进顶层，而是倾向于把“转发”“停顿”“分支”拆成相对独立的小模块。这样做虽然在连线数量上稍微复杂一些，但模块职责清楚，后续继续扩展时也更容易定位问题。

== 本阶段项目状态

截至当前 Lab4 分支，项目已经具备以下核心能力：

- 支持整数基本运算、访存、跳转、分支以及乘除法扩展；
- 支持数据前递、load-use 停顿与分支冲刷；
- 支持 CSR 指令、CSR 文件和 Difftest 相关 CSR 状态输出；
- 在现有实验要求下已经可以通过对应测试。

从整个项目演进的角度看，Lab4 的意义不是孤立地“多做了几个 CSR”，而是让这颗 CPU 第一次具备了较完整的架构状态管理能力。寄存器堆之外的系统级状态被正式纳入流水线，这为后续实现异常、中断、特权切换与更完整的操作系统支持打下了结构基础。

#quote[
  插图建议：现有的 [pipeline.png] 已适合放在本章开头。
  如果还想补一张总结图，最推荐的是“顶层模块连接图”或“Lab1-Lab4 演进图”，
  放在本章末尾，用来展示整个项目如何从基础流水线逐步扩展到当前状态。
]
