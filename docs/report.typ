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

= 添加新功能

== 跳转指令

=== version 1: 立即跳转

#figure(
  image(width: 100%, "asset/branch-instant.gif"),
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

=== _version 2: 信号跳转_

可恶的助教引入了可变内存延迟，导致 version 1 在 IFU 中跳转 PC 的过程中会出现 请求时改变地址的问题#emoji.face.angry.red，违反指令总线规定。
但是我想到了使用信号暂存的方式来给指令总线流出完成请求的时间#emoji.face.nerd。

#figure(
  image("asset/branch-signal.gif"),
  caption: [信号跳转示意图]
)

面对引入了真实握手协议与可变延迟的指令总线（`ibus`），直接在分支发生时强行修改 IFU 的当前 PC 会导致总线请求地址在传输中途发生突变，严格违反了硬件总线的*地址稳定性规则（Address Stability Rule）*。为了使 IFU 成为一个遵守协议的总线主设备，同时不遗漏任何来自 EXU 的分支跳转，本架构引入了同步信号暂存槽（Signal Slot）机制。

具体实现方式如下：

/ 信号捕获与解耦 (Signal Slot): 新增一个单深度的同步状态机（`signal_slot` 模块）。当 BU 计算出跳转成立时，它会发出仅持续一个周期的脉冲信号。`signal_slot` 在时钟边沿捕获该脉冲以及目标地址 `br_dst`，并将其持久化为稳定的 `br_signal` 供 IFU 读取。这完美实现了控制流发送方与接收方的时序解耦。

```sv
/* Branch Signal Slot */
logic br_signal;
addr_t br_dst_signal;
logic ack_br_signal;
signal_slot #(addr_t) br_signal_slot (
  .clk        (clk),
  .rst        (reset),
  .din        (br_dst),
  .dout       (br_dst_signal),
  .push       (br),
  .has_signal (br_signal),
  .ack        (ack_br_signal)
);
```

/ 组合逻辑阻塞 (Combinational IFU): IFU 保持为纯组合逻辑。在发起总线请求后，它会无视外界的跳转中断，通过逻辑死锁维持当前的 `curr_pc` 状态不变，确保 `ibus` 看到绝对稳定合规的请求地址。
/ 延后响应与指令冲刷 (Ack & Squash): 当缓慢的内存终于返回数据并拉高 `data_ok` 时，IFU 的组合逻辑解除阻塞，并第一时间检查暂存的 `br_signal`。若存在跳转信号，说明刚才耗时取到的指令属于错误路径（预测失败）。IFU 会果断将其丢弃（向下一级输出 NOP 空指令），同时将 `next_pc` 导向分支目标，并同步发出 `ack_br_signal` 清空信号槽，无缝开启新路径的取指。

```sv
always_comb begin: pc_driver
  ack_br_signal = 1'b0;
  if (!ibus_resp.addr_ok || !ibus_resp.data_ok) // wait for ibus
    next_pc = curr_pc;
  else if (br_signal) begin
    next_pc = br_dst_signal;
    ack_br_signal = 1'b1;
  end else
    next_pc = curr_pc + 4; // sequential execution
end

always_comb begin : output_driver
  except = 1'b0; // ibus stall is not considered a exception
  out = IFDEFAULT;
  /* Discard instruction if branch. */
  if (ibus_resp.addr_ok & ibus_resp.data_ok & !br_signal) begin
    out.instr = ibus_resp.data;
    out.pc = curr_pc;
  end
end
```

/ 寄存器立即清理: 虽然指令总线可以等，但是寄存器必须在出现跳转请求时立即清理，所以 Flush 信号由 Branch Unit 直接控制。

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

= 仿真测试

#figure(
  image("asset/simulation.png"),
  caption: [Simulation Result]
)

仿真测试编译对代码要求较高，需要简单修改一下一些 wire 的定义使用顺序。

并且由于 Vivado Xsim 使用的是 4-state simulation，开始的垃圾数据由`X`表示，需要将原来 ALU 代码中的`$fatal`语句改为`$warning`。
为了保证安全性，给 ALU 添加了 `except` 输出来指示异常，防止非法语句影响后续执行。

```vs
  /* ALU Execution */
  case (op.op)
    ARITH_ADD: res = op1 + op2;
    ARITH_SUB: res = op1 - op2;
    // ...
    default: begin
      except = 1'b1;
      res = 64'b0;
`ifndef SYNTHESIS
      $error("Unrecongnized alu operation: %d.", op.op);
`endif
    end
  endcase
```
```sv
/* Execution Unit Output */
always_comb begin : output_driver
  stall = !alu_done;
  out = EXDEFAULT;
  except = alu_except;
  if (!stall & !except) begin
    // ...
  end
end
```

= 上板测试

由于`Vivado`安装在`WSL2`环境下，上板测试使用了`usbipd`将 FPGA 开发板端口暴露至`WSL2`环境中；并使用`screen`指令读取端口数据。
```sh
# Windows

# Find the usb bus.
usbipd list

# Bind bus.
usbipd bind --busid <listed_busid>

# Attach to wsl2.
usbipd attach --wsl <distribution> --busid <listed_busid>

# Detach from wsl2.
usbipd detach --all

# Unbind bus.
usbipd unbind --all
```

```sh
# WSL2

# Check port.
lsusb

# Install vivado cable drivers.
sudo ./tools/Xilinx/Vivado/2018.3/data/xicom/cable_drivers/lin64/install_script/install_drivers/install_drivers

# Read serial output from board.
sudo screen /dev/ttyUSB1
```

/ 实验结果:
#figure(
  image("asset/serial_output.png")
)

= 测试程序编译

https://github.com/26-Arch/testgen 提供的工具链缺少`start.S`，以下是根据`link.ld`&`test.cc`补充的`start.S`：

```asm
.section .text
    .global _start

_start:
    # 1. Setup the stack pointer using the symbol from link.ld
    la sp, _stack_top

    # 2. Clear the .bss section (Zero-initialize global variables)
    la t0, __bss_start
    la t1, __bss_end
    bge t0, t1, end_clear_bss

clear_bss_loop:
    sd zero, 0(t0)            # Write 8 bytes of 0
    addi t0, t0, 8            # Move pointer by 8 bytes
    blt t0, t1, clear_bss_loop

end_clear_bss:
    # 3. Call the main function in test.cc
    call main

    # 4. Custom NEMU/Verilator Trap to halt the simulation
    .word 0x0000006b

    # (Optional fallback) If the trap handler somehow returns,
    # catch it in a loop so it doesn't execute garbage memory.
halt:
    j halt
```

补充完`start.S`文件后成功编译测试文件，运行得到正确结果。

```cmd
...
The first instruction of core 0 has commited. Difftest enabled. 
hello, world
Core 0: HIT GOOD TRAP at pc = 0x8000002c
total guest instructions = 67
instrCnt = 67, cycleCnt = 500, IPC = 0.134000
...
```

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

+ *可变总线延迟（Dynamic Latency）违背地址稳定性规则*：
  由于测试环境更新，引入了真实的 `ibus` 和 `dbus` 可变延迟。当 IFU 正在阻塞等待内存响应时，若 EXU 解析出分支跳转并立即修改了当前的 PC，会导致正在进行中的总线请求地址发生突变，直接引发测试框架的总线错误（Abort）。
  
  *解决方法*：引入信号暂存机制（Signal Slot）解耦控制流。将 IFU 保持为纯组合逻辑，新增一个同步的单深队列暂存器来捕获单周期的分支请求。IFU 在等待内存期间严格保持当前请求地址不变；当内存握手终于完成（`data_ok`）时，IFU 的组合逻辑检查暂存的跳转信号，若存在分支请求，则果断丢弃刚取到的失效指令（替换为 NOP），将下一周期的 PC 导向分支目标，并向暂存器发出 `ack` 信号清空队列。这一设计完美兼顾了总线时序协议与精准的控制流转移。

+ *“内存墙”导致的 IPC 性能骤降*：
  在顺利通过功能测试后，性能统计显示 Lab3 的 IPC 仅为 0.209 。起初怀疑是流水线气泡未能正确消除或分支预测惩罚过高。

  *解决方法*：经过波形与时序分析，确认这是真实的“内存墙（Memory Wall）”现象，而非硬件逻辑 Bug。由于每次取指（IF）和访存（LS）都必须原地等待内存长达 4~5 个周期的动态响应，导致 CPU 大部分时间处于 `stall` 冻结状态（1 条指令 / 5 个周期 = 0.2 IPC）。这一数据证明了流水线的互锁（Interlock）与阻塞信号正在绝对安全、正确地保护着数据流。这也明确了流水线设计的下一个重要迭代方向：引入 L1 Cache 以打破冯·诺依曼架构的内存瓶颈。

= 性能测试

本架构在仿真环境下的核心性能指标如下（开启动态访存延迟）：

#table(
  columns: 2,
  [*Architecture*], [Pipeline],
  [*IPC (Lab1)*], [0.272],
  [*IPC (Lab1-Extra)*], [0.036],
  [*IPC (Lab2)*], [0.203],
  [*IPC (Lab3)*], [0.209],
  [*IPC (Lab3-Extra)*], [0.125],
  [*Critical Path Delay(ns)*], [4.800],
  [*Estimated Frequency(MHz)*], [208.33],
)

= 项目总览与核心设计理念

此部分介绍整个项目的核心设计，与实验报告关系不大。

#figure(
  image(height: 70%, "asset/pipeline.gif"),
  caption: [流水线 CPU 架构总览图]
) <architecture_overview>

== 设计理念

=== Units & Registers (Manager vs. Worker)
在流水线架构中，模块被严格划分为存储状态的时序逻辑“寄存器（Registers）”与执行纯组合逻辑的“计算单元（Units）”。Registers 仅负责在 `clk` 边沿锁存和传递 0/1 状态，而 Units（如 IDU、LSU）充当纯组合逻辑计算器，反映寄存器的当前状态。这种架构上的高度隔离让硬件调试变得极为直观可控。

=== Data & Operation (操作与数据分离)
如前文重构思路所述，本设计强迫所有流水段完全依赖于 IDU 发出的 Operation Struct。下游的执行单元（Worker）不再包含任何用于猜测指令意图的冗余控制逻辑，只需提取所需的数据（Data），并严格按照总线传入的规则（Operation）进行底层算术或访存。这种模式实现了指令控制与数据通路的深度解耦。

=== Exception Handling (防御性与安全降级)
本项目的代码遵行 Correct by Construction 原则，CPU 必须为任何未知的非法输入做好准备。当任何一个 Unit 遇到不支持的操作或发生异常时，它*必须*输出一个合法的“有效空指令（VALID NOP）”并附带异常标志传递下去，而不是在原地产生未定义行为或导致仿真器崩溃。这些异常标志会随着数据流向下传递，只会在流水线的最后阶段（Write-back 提交时）才决定是否触发中止（Abort）。这确保了流水线的脏数据或预测错误路径在被冲刷前，绝不会污染整个机器的架构状态。