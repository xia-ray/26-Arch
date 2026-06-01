#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture (H)\nLab+ Report",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= Lab Statement

Design a out of order `RISC-V` CPU compliant with the `RV64I` specification with `M` extensions.
We leave out the the mmu, exception, and interruptions for the sake of simplicity.

= Architecture Design

The cpu uses a register renaming & instruction reordering OoO architecture.
We choose to use a uniform instruction queue and issue queue since it is closer to modern CPU designs.

#figure(
  image("asset/architecture.svg"),
  caption: [Overall Architecture]
)

The design is split into a frontend and a backend with different responsibilities:

#table(
  columns: 3,
  [], [Frontend], [Backend],
  [Core Feature], [
    Instruction Fetch \
    Instruction Decode \
  ], [
    Register Renaming \
    Instruction Issue \
    Execution \
    Write Back \
    Commit \
  ],
  [Optimization], [
    Branch Prediction \
    Instruction Fusion \
  ], [
    Forwarding \
    Memory Cache \
    Multiplication & Division Optimizations
  ]
)

== Out of Order Architecture

The design uses register renaming, instruction reorder buffer, and a common issue and completion queue.

#figure(
  image("asset/backend.svg")
)<fig:backend>

Every instruction will go through these events chronologically:
#figure(
  table(
    columns: 2,
    table.header([Event], [Cycles]),
    [Instruction Fetch], [Bus Latency Dependent],
    [Instruction Decode], [1],
    [Register Rename &\ Reorder Buffer Registration], [1],
    [Issue Queue], [Pipeline State Dependent],
    [Physical Register Read], [1],
    [Functional Unit], [Instruction Dependent],
    [Completion Buffer], [Pipeline State Dependent],
    [Write Back & Update Reorder Buffer], [1],
    [Commit], [1]
  ),
  caption: [Instruction Lifetime]
)<table:instr-lifetime>

#figure(
  image("asset/instruction_trace.png"),
  caption: [Instruction Trace]
)

Here is a table showing how it compares to the classic Tomasulo architecture:

#table(
  columns: 3,
  table.header([Design Choices], [Tomasulo], [My Project]),
  [Register Rename], [#sym.checkmark], [#sym.checkmark],
  [Instruction Buffer], [Reserve Station\ (per Functional Unit)], [Common Issue Queue],
  [Write Back Buffer], [Common Data Bus], [Completion Buffer + Limited Data Bus],
  [In Order Commit], [Instruction Reorder Buffer], [Instruction Reorder Buffer]
)


