#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture\nLab2 Report",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 实验要求
本次实验（Lab2）的核心目标是为流水线 CPU 增加数据内存的读写支持。具体要求如下：
1. *指令实现*：实现基础的 Load/Store 指令（`ld, sd, lb, lh, lw, lbu, lhu, lwu, sb, sh, sw`）以及 `lui` 指令。
2. *内存总线交互*：在访存（Memory）阶段正确处理数据总线（`dbus`）的 `dreq` 和 `dresp` 信号，利用 `data_ok` 和 `addr_ok` 实现握手协议。
3. *数据对齐与掩码*：正确处理 `dreq` 中的 `addr`、`data`、`strobe`（字节使能掩码）和 `size` 字段，处理非对齐地址带来的数据移位问题。

= 添加新功能：Load / Store 指令与访存总线设计
在添加内存读写功能时，我的主要思路是严格区分“请求发起（Request）”与“响应处理（Response）”的数据流。`load_store_unit.sv` （LSU）作为处理访存的核心逻辑单元，被设计为包含两个独立的组合逻辑块：

```SystemVerilog
u3 offset;
u8 strobe;
always_comb begin : strobe_cal
  offset = in.ls_addr[2:0];
  if (in.ls_op.ls_type == LS_STORE) begin
    case(in.ls_op.size)
      MSIZE1: strobe = 8'b0000_0001 << offset;
      MSIZE2: strobe = 8'b0000_0011 << offset;
      MSIZE4: strobe = 8'b0000_1111 << offset;
      MSIZE8: strobe = 8'b1111_1111 << offset;
      default: begin
        strobe = 8'b0;
        $fatal(1, "Invalid ls size: %b.", in.ls_op.size);
      end
    endcase
  end else begin
    strobe = 8'b0; 
  end
end
```

*请求驱动（Request Driver）*：
- 内存总线默认会将地址向下对齐到 8 字节。为了向内存写入正确位置的数据，CPU 需要自己计算偏移量 `offset = in.ls_addr[2:0]`。
- 根据指令的 `size` 生成基础使能掩码，并将其左移 `offset` 位生成最终的 `strobe` 信号。
- 写入的数据同样需要对齐：将寄存器传来的 64 位数据按 `in.ls_data << (offset * 8)` 进行位移（注意字节到比特的乘 8 转换），确保数据恰好落在 `strobe` 掩码生效的通道上。

*响应驱动（Response Driver）*：
- 当 `dresp.data_ok` 到达时，读取出的 64 位总线数据首先通过 `dresp.data >> (offset * 8)` 右移，将目标有效字节对其到最低位。
- 根据指令要求（符号位 `in.ls_op.sgn` 与访存大小），对截取出的数据进行精确的符号扩展（`SGNEXT`）或零扩展，再传递给写回阶段。


= 代码重构与架构优化思路
为了支持更复杂的指令和多周期操作，我对原有的流水线进行了深度的重构。重构的核心思路是*“一次译码，结构体传递，彻底解耦”*。

*统一指令译码（Struct-based Passing）*：
之前的设计往往容易在后续的执行单元中保留部分的 `opcode` 或 `funct3` 判断逻辑。在本次重构中，我将所有的译码工作严格收敛至 Instruction Decode Unit (IDU)。IDU 会将指令解析为包含所有下游控制策略的结构体（`ex_op_t`, `ls_op_t`, `wb_op_t`）。执行单元（EXU）和访存单元（LSU）不再“认识”指令，只负责“盲目”执行传入的 `op` 结构体策略。
#block(
  breakable: false,
  grid(
    columns: 2,
    gutter: 2em,
    ```SystemVerilog
    typedef struct packed {
      creg_addr_t rs1, rs2;
      word_t imm; // data
      ex_op_t ex_op; // op
      ls_op_t ls_op; // op
      wb_op_t wb_op; // op
      //...
    } id_out_t;
    ```,
    ```SystemVerilog
    typedef struct packed {
      addr_t ls_addr;
      word_t ls_data;
      ls_op_t ls_op;
      word_t wb_data;
      wb_op_t wb_op;
      //...
    } ex_out_t;
    ```,
    
    ```SystemVerilog
    typedef struct packed {
      word_t wb_data;
      wb_op_t wb_op;
      //...
    } ls_out_t;
    ```,
    ```SystemVerilog
    typedef struct packed {
      addr_t pc;
      instr_t instr;
      logic trap;
      logic wen;
      u8 wdest;
      word_t wdata;
    } wb_out_t;
    ```,
  ),
)


*组合逻辑与握手状态的分离*：
在对接 `dbus` 时，我将 LSU 重构为纯组合逻辑单元。它不直接维持等待状态，而是通过输出 `stall` 信号向顶层的 `ex_ls_reg` 施加反压。这种重构将状态机上浮到了流水线寄存器中，使得逻辑单元的内部代码变得极为清晰。


= 遇到的问题与解决方法

== 1. Use after Load 处理与 Forwarding 脏数据
*问题描述*：当 EX 阶段的指令依赖于 LS 阶段正在加载的数据时，会产生 Load-Use Hazard。最初在 `forward_unit` 中处理此冲突时，虽然正确拉高了 `stall` 信号，但无条件置位了 `fwd1.overwrite = 1'b1`，导致在 Stall 周期内向 EXU 传递了未初始化的脏数据。这在处理多周期乘除法指令时，会导致除法器锁存错误的操作数，进而导致后续状态崩溃。

*解决方法*：修改了 `forward_unit` 的逻辑，将 `overwrite` 的置位严格嵌套在非 Stall 的分支中。同时，在 `core.sv` 中利用 `ex_ls_reg` 的 `.flush(fwd_stall & ~ls_stall)` 端口，在 Load 完成的瞬间向下游精准插入一个 Bubble（NOP），完美解决了 Hazard。


= 性能测试
在完成重构与新功能添加后，CPU 成功通过了 Lab2 的基础指令测试以及附带的多周期乘除法与内存混合测试（`lab1-extra-test`）。
根据运行日志，CPU 最终成功提交了 469 条指令，总耗时 5010 个仿真周期，整体 IPC（Instructions Per Cycle）约为 `0.093613`。由于存在大量的指令与数据内存握手等待（Cache 尚未实现）以及多周期除法器开销，当前的低 IPC 是完全符合客观预期的，且数据通路的计算正确性得到了完美验证。

#table(
  columns: 4,
  table.header(
    [Archtecture],
    [IPC (Lab2)],
    [Path Latency (ns)],
    [Estimated Freq (MHz)]
  ),
  [Single Cycle\ (Mul & Div)], [0.500], [(DBus Dependent)], [?],
  [Pipeline\ (Mul & Div)], [0.415], [13.719], [72.9],
)

= 项目总览与核心设计理念

#figure(
  image("pipeline.svg"),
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
