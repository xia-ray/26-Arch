#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture\nLab3 Report",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 实验要求

== 基本要求

增加 RISC-V CPU 对*跳转指令*、*移位指令*、和*位操作指令*的支持。具体的指令有：
/ 跳转指令: `beq, bne, blt, bge, bltu, bgeu, auipc, jalr, jal`
/ 移位指令: `slli, srli, srai, sll, srl, sra, slliw, srliw, sraiw, sllw, srlw, sraw`
/ 位操作指令: `slti, slt, sltu, sltiu`

实现后应通过 `test-lab3` & `test-lab3-extra` 。

== 测试程序编译

利用 `riscv64-unknown-elf-g++` 编译器和 https://github.com/26-Arch/testgen 提供的基本库编写 `C++` 程序使用测试框架运行。

= 添加新功能：

== 跳转指令

#figure(
  image(width: 100%, "asset/branch.svg"),
  caption: [跳转指令执行示意图]
) <branch_handling>

新增特殊模块 Branch Unit (BU) 负责控制跳转。在硬件实现上，BU 被刻意设计为与 ALU 平行的独立计算单元。RISC-V 规范明确指出：“条件分支指令的目标地址通过将符号扩展的 12 位 B 型立即数加到 PC 上来计算。” 若由 ALU 同时负责计算目标地址（`pc + imm`）与条件比较（`rs1 == rs2`），会引发严重的结构冒险。因此，EXU 将运算结果和指令操作通过分支请求总线（branch request）传递给内置独立比较器的 BU。

#show raw.where(block: true): set block(breakable: false)
```sv
typedef enum u3 {
  BR_NONE,
  BR_JUMP,
  BR_BEQ,
  BR_BNE,
  BR_BLT,
  BR_BGE,
  BR_BLTU,
  BR_BGEU
} br_op_t;
```
```sv
/* Branch Request */
typedef struct packed {
  addr_t dst;
  word_t rdata1, rdata2;
  br_op_t op;
} br_req_t;
```

BU 纯粹通过组合逻辑对是否进行分支进行判断，一旦判断成立，立即在当前时钟周期的上升沿到来前发出 `flush` 信号，清理 IF/ID 和 ID/EX 寄存器中刚取出的错误指令，并要求 IFU 强行跳转至分支位置。

```sv
always_comb begin : output_driver
  br = 1'b0;
  br_dst = req.dst;
  case (req.op)
    BR_NONE:  br = 1'b0;
    BR_JUMP:  br = 1'b1;
    //...
    BR_BGEU:  br = (req.rdata1 >= req.rdata2);
  endcase
end
```

== 位移指令 & 位操作指令

位移指令 & 位操作指令均通过扩展 ALU 运算进行实现。由于 Lab2 的重构设计，只需对 IDU 和 ALU 进行少量改动就可以支持新的指令，并且重新利用了 `alu_op_t` 中的 `sgn` 和 `wd` 字段来判断符号扩展和 32 位指令。

```sv
typedef enum u4 {
  ARITH_ADD,
  //...
  ARITH_LT,
  ARITH_SL,
  ARITH_SR
} arith_op_t;
```
```sv
/* ALU Execution */
case (op.op)
  ARITH_ADD: res = op1 + op2;
  // ...
  ARITH_LT: begin
    if (op.sgn) res = {63'b0, $signed(op1) < $signed(op2)};
    else res = {63'b0, op1 < op2};
  end
  ARITH_SL: begin
    if (op.wd) res = op1 << op2[4:0];
    else res = op1 << op2[5:0];
  end
  ARITH_SR: begin
    if (op.sgn) begin
      if (op.wd) res = $signed(op1) >>> op2[4:0];
      else res = $signed(op1) >>> op2[5:0];
    end else begin
      if (op.wd) res = op1 >> op2[4:0];
      else res = op1 >> op2[5:0];
    end
  end
  // ...
endcase
```

对于算术右移指令（SRA/SRAI），ALU 直接利用 SystemVerilog 的原生操作符，通过 `$signed()` 强制转换操作数，使得底层的逻辑门在右移时自动复制符号位。对于小于置位指令（SLT/SLTU），同样通过 `sgn` 标志位引导独立的比较逻辑直接输出 64 位宽的布尔值 1 或 0。

= 遇到的问题与解决方法

在指令扩展的过程中，主要遇到了以下三个微架构层面的数据与时序问题：

+ *JAL/JALR 目标地址与返回地址写回冲突*：
  跳转指令不仅需要改变 PC，还需要将返回地址写入目标寄存器。在初版设计中，写回阶段（Write-back）默认接收 ALU 的输出。但此时 ALU 正在计算 `pc + imm`（即跳转目标地址），导致目标地址被错误地写入了 `rd`。
  *解决方法*：在 EXU 的输出驱动段增加特殊的路由逻辑。当检测到 `BR_JUMP` 信号时，强制将写回总线（`wb_data`）拦截并替换为 `in.pc + 4`，而 ALU 的计算结果则专属用于修改下一周期的 PC。

+ *32位移位指令（如 sllw）的越界移位导致数据清零*：
  在执行如 `sllw x5, x6, x7` 且 `x7` 的值为 32 时，初版 ALU 会将数据左移 32 位，导致低 32 位被全部清零。然而，RISC-V 手册规定：“SLLW、SRLW 和 SRAW 操作 32 位值……移位量由 rs2[4:0] 给出。” 这意味着当移位量为 32（二进制 `10_0000`）时，其低 5 位为 0，实际应当执行 0 位移位。
  *解决方法*：在 ALU 中引入严格的移位量掩码截断，根据指令的 `wd` 标志位，使用三目运算符 `op.wd ? op2[4:0] : op2[5:0]`，确保 32 位指令强制忽略第 5 位。

+ *控制流引发的幽灵指令泄露*：
  在早期的测试中，由于流水线冲刷（Flush）信号未能在时钟边缘正确同步，导致本该被丢弃的指令泄露进了 EXU 改变了架构状态。
  *解决方法*：明确组合逻辑的时序。将 BU 产生的 `br_taken` 信号转化为全局冲刷信号，直接硬连线至 `if_id_reg` 与 `id_ex_reg` 的清空输入端。在下一个时钟上升沿到来时，硬件会直接舍弃错误数据并锁存一个合法的 NOP 指令。

= 性能测试

本架构在仿真环境下的核心性能指标如下：

#table(
  columns: 2,
  [*Architecture*], [Pipeline],
  [*IPC (Lab1)*], [0.500],
  [*IPC (Lab1-Extra)*], [0.038],
  [*IPC (Lab2)*], [0.415],
  [*IPC (Lab3)*], [0.407],
  [*IPC (Lab3-Extra)*], [0.166],
  [*Critical Path Delay(ns)*], [13.759],
  [*Estimated Frequency(MHz)*], [72.6],
)

= 项目总览与核心设计理念

#figure(
  image(height: 70%, "asset/pipeline.svg"),
  caption: [流水线 CPU 架构总览图]
) <architecture_overview>

== 设计理念

=== Units & Registers (Manager vs. Worker)
在流水线架构中，模块被严格划分为存储状态的时序逻辑“寄存器（Registers）”与执行纯组合逻辑的“计算单元（Units）”。Registers 仅负责在 `clk` 边沿锁存和传递 0/1 状态，而 Units（如 IDU、LSU）充当纯组合逻辑计算器，反映寄存器的当前状态。这种架构上的高度隔离让硬件调试变得极为直观可控。

=== Data & Operation (操作与数据分离)
如前文重构思路所述，本设计强迫所有流水段完全依赖于 IDU 发出的 Operation Struct。下游的执行单元（Worker）不再包含任何用于猜测指令意图的冗余控制逻辑，只需提取所需的数据（Data），并严格按照总线传入的规则（Operation）进行底层算术或访存。这种模式实现了指令控制与数据通路的深度解耦。

=== Exception Handling (防御性与安全降级)
本项目的代码遵行 Correct by Construction 原则，CPU 必须为任何未知的非法输入做好准备。当任何一个 Unit 遇到不支持的操作或发生异常时，它*必须*输出一个合法的“有效空指令（VALID NOP）”并附带异常标志传递下去，而不是在原地产生未定义行为或导致仿真器崩溃。这些异常标志会随着数据流向下传递，只会在流水线的最后阶段（Write-back 提交时）才决定是否触发中止（Abort）。这确保了流水线的脏数据或预测错误路径在被冲刷前，绝不会污染整个机器的架构状态。