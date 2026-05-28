#import "TypstTemplate/template/casual.typ": casual

#show: casual

#set document(
  title: "Computer Architecture (H)\nLab+ Report",
  author: "夏澄奕 24302010011",
  date: datetime.today()
)

#title()

= 实验

== Architecture Design

The cpu uses a register renaming & instruction reordering OoO architecture.

=== Frontend

The cpu frontend is responsible for:
- Instruction Fetch
  - Branch Prediction
- Instruction Decode
  - Instruction Decomposition & Fusion

=== Backend

The cpu backend is responsible for:
- Instruction to Operation Translation (Instruction Decomposition & Fusion)
- Register Mapping
- Execute Operations from the Operation Queue
  - ALU Operation
  - Branch Operation
  - Load/Store Operation


