#import "TypstTemplate/lib.typ": casual, secondary

#show: casual

#set document(
  title: "Computer Architecture (H)\nLab+ Report",
  author: "Veyl",
  date: datetime.today()
)

#title()

= Lab Statement

Design a out-of-order `RISC-V` CPU compliant with the `RV64I` specification with `M` extensions.
We leave out the the mmu, exception, and interrupts for the sake of simplicity.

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

=== Reorder Buffer (ROB) <ROB>
#let ROB = link(<ROB>)[reorder buffer]

The reorder buffer stores instruction entries registered from the frontend. The ROB maintains a FIFO order to ensure commit order and therefore execution correctness.

=== Register Alias Table (RAT) <RAT>
#let RAT = link(<RAT>)[register alias table]

The RAT converts architecture register addresses to physical registers. It keeps a free list of available physical register address add assigns the incoming instruction a vacant address as well as a stale address that points to the same architecture register. The stale address is freed when the assigned instruction commits since at that point no instructions in the hardware state reference the same physical register.

=== Load Store Queue (LSQ) <LSQ>
#let LSQ = link(<LSQ>)[load store queue]

The LSQ acts similar to the #link(<ROB>)[ROB] in that it stores information about load/store instructions in _chronological_ order.

Load/store instructions are assigned a LSQ entry along side the ROB registration.
When a _load_ instruction reaches the actual load-store unit (LSU), it executes the load instruction and emits a normal completion packet.
When a _store_ instruction reaches the LSU, the memory address gets calculated but not the actual store. The store operation is executed upon commit because:
+ Store instructions don't write to registers so that makes commit simpler.
+ It enables precise exceptions, even though this design doesn't implement exceptions.

== Speculative Control <SpecCtrl>
#let SpecCtrl = link(<SpecCtrl>)[speculative control unit]

The #SpecCtrl is responsible for tracking the speculative state of the backend.
It takes 2 types of inputs to control the speculative state:
+ Step: The speculative depth get _incremented_.
+ Receive Branch Packet: It receives a branch packet from the branch unit and decides to _either_:
  - Flush the speculative instructions in the backend and recover the #RAT, #ROB, & #LSQ.
  - Confirm the speculative instructions in the backend by wiping the speculative tag.
  Both actions allows the #SpecCtrl to retrieve the speculative tag for reuse.

== Branching

Branch instructions are unique in that it requires the backend to send a redirection address to the frontend.

The current project handles branching with the following design:
+ The branch instruction flows from the frontend to the backend in a standard fashion.
+ When a branch instruction reaches the backend. It steps the speculative state of the backend for the instructions afterwards.
+ The instruction reaches the branch unit and the redirection address get calculated. Then a branch packet is sent to the #SpecCtrl with prediction correctness & the speculative state it caused.
+ The #SpecCtrl decide whether to _flush_ the speculative instructions in the backend or _confirm_ them based on if the prediction was correct.

= Optimizations

== LSQ Forwarding

The #link(<LSQ>)[LSQ] can forward already loaded data or data about to be written to active LSUs if the LSU load memory bytes match previous entries.

= Code Guideline

This part only covers styles specific to the current project. General good coding rule of thumbs like file lengths and the single responsibility principle will not be explicitly mentioned.

It is also worth mentioning that the following guidelines only apply to code that is fully covered by the current project. For interacting with external modules, it is the module at the interaction point to maintain that protocol.

/ Background:

Unlike in a fixed pipelined CPU where stages are clearly separated by #link(<pipeline-register>)[pipeline registers], modules in the OoO architecture often have complex internal state logic. Therefore a worker & data split for modules is not elegantly applicable to this project and new coding style rules are _enforced_.

#secondary[
  By pipeline registers in pipeline designs we specifically mean the registers that store execution state for a single instruction.
]<pipeline-register>

== Hierarchy

Some module connections need to describe more than data movement. In particular, speculative pipeline paths need a semantic hierarchy so that control events can be relayed in a predictable direction.

For these paths, the sender of a `pipeline_com` interface is considered _upstream_ and the receiver is considered _downstream_. The collection of `pipeline_com` connections in a subsystem should form a clean directional graph from upstream modules to downstream modules with no loops. This graph defines the flush relay order: a downstream module may request that upstream speculative state be discarded, and each module relays that request further upstream through its incoming `pipeline_com` ports.

Normal `uni_com` connections do not establish this hierarchy. They only describe a valid-consume dataflow.

== Unidirectional <unidirectional-dataflow>

#secondary[
  By unidirectional dataflow we mean that the meaningful data only goes from 1 module to the next, not that there are only output signals for the sender module and input signals for the receiver module.
]

/ Solution:

For 1-way dataflows (e.g. The functional units send completion packets to the completion buffer.), we adopt a valid-consume design pattern:

The sender should expose 2 signals for the dataflow interface:
- The actual transferred data.
- Whether the data is valid for the current clock cycle.
Once the exposed signal is valid, the exposed data _cannot_ be changed until either: new valid data is being sent, or the data is no longer valid. Once data is consumed, the output _must_ either change to new valid data or become invalid.
Otherwise the stale data will be interpreted as a duplicate by the receiving module.

The receiver should receive the above signals _and_ expose a consume signal. The consume signal is only meaningful when `valid` is high, and should remain low when `valid` is low. When the sender sees `consume` high for a valid packet, the current packet has been consumed and the sender _must_ either expose a different valid packet or make the output invalid in the next cycle. Otherwise the stale data will be interpreted as a duplicate by the receiving module.

Data transfer completes exactly in the cycle where `valid & consume` is `true`.

/ Explanation:

It is easy to see that this communication protocol serves as a replacement for the classical stall signal in the pipelined design.
The reason why this design is chosen is that it better reflects the OoO design principle of eliminating unused resources and makes it more natural for the sender module to manage the upstream control flow.
This pattern also allows the receiver to consume data _combinationally_ from the sender valid signal, which therefore eliminates performance concerns.

However, in actual implementation the sender module often has to maintain seperate registers for the output, which corresponds to the pipeline registers.

== Bidirectional Communication

/ Solution:

For bidirectional inter-module communication, we adopt the request-response design pattern.
The concrete specification:
+ The request sender has to maintain the request _until the request is finished_.<bidirectional_communication-rule-1>
+ The opposite can be said for the response signal. The responder only has to maintain the response signal for _1_ cycle. It is the requester's responsibility to latch the response if necessary.<bidirectional_communication-rule-2>
+ Only _1_ request can be in flight at once. This means the requester's requests will be ignored if the responder is busy processing a request from either the same requester or other requesters. _For concurrent requests, establish multiple request-response buses._ <bidirectional_communication-rule-3>

/ Explanation:

#link(<bidirectional_communication-rule-1>)[Rule 1] and #link(<bidirectional_communication-rule-2>)[rule 2] works hand in hand to make sure that only 1 request can be in flight and that the requester doesn't forget about the current request.
Allowing multiple requests in flight introduces problems with flushes or when the responder request buffer becomes full.

== Flush

For speculative pipelines, `pipeline_com` extends the `uni_com` valid-consume signals with a reverse-direction `ctrl` signal and `ctrl_data` payload. The data packet still flows from sender to receiver, while `ctrl` flows from receiver to sender according to the hierarchy defined by the `pipeline_com` graph.

`consume` and `ctrl` have different meanings. `consume` means that a valid packet has been accepted by the receiver. A flush control event means that the packet stream contains speculative state that should be discarded. Therefore a flush control event must not be treated as a consume event.

When a module receives a flush control event from a downstream `pipeline_com` port, it should invalidate the speculative state it owns and relay the control event to its upstream `pipeline_com` inputs. The `ctrl_data` payload carries the information needed by upstream modules to reset their state, such as a redirect PC for the frontend.

If a module has multiple downstream modules, then the `ctrl` signal of those downstream modules should be asserted at the same time for a shared flush event. This keeps the hierarchy graph consistent and prevents different downstream paths from observing different speculative histories.

== Signals

Signals are state outputs for a module. They are pure data ports that tells the outside what state the module is in and therefore _does not_ modify internal state.

= Implementation

_Code snippets showed in this section can vary from the actual source code for the sake of clarity or simplicity._

== Frontend

```sv
module frontend (
    input logic       clk, rst,
    ibus.req          ibus_req_io,
    pipeline_reg.src  instr_packet_o[ISSUE_WIDTH]
);
```

=== Branch Predictor
```sv
module branch_pred (
    input logic       clk, rst,
    br_pred.pred_resp resp_io
    input br_packet_t update_i
);
```

=== PC

```sv
module pc (
    input logic       clk, rst,
    br_pred.req       br_pred_req_io,
    pipeline_reg.src  pc_o[ISSUE_WIDTH]
);
```

=== Instruction Fetch
```sv
module instr_fetch (
    input logic       clk, rst,
    pipeline_reg.dst  pc_i,
    ibus.req          ibus_req_io,
    pipeline_reg.src  fetch_packet_o[ISSUE_WIDTH]
);
```

=== Instruction Decode
```sv
module instr_decode (
    input logic       clk, rst,
    pipeline_reg.dst  fetch_packet_i[ISSUE_WIDTH],
    pipeline_reg.src  decode_packet_o[ISSUE_WIDTH]
);
```

=== Fusion Queue
```sv
module fusion_queue (
    input logic       clk, rst,
    pipeline_reg.dst  decode_packet_i[ISSUE_WIDTH],
    pipeline_reg.src  instr_packet_o[ISSUE_WIDTH]
);
```

== Backend
```sv
module backend (
    input logic       clk, rst,
    dbus.req          dbus_req_io,
    pipeline_reg.dst  instr_packet_i[ISSUE_WIDTH],
);
```

=== Dispatch

```sv
module dispatch (
    input logic         clk, rst,
    pipeline_reg.dst    instr_packet_i[ISSUE_WIDTH],
    pipeline_reg.src    dispatch_packet_o[ISSUE_WIDTH],

    rob_register.req      rob_register_req_io,
    rat_register.req      rat_register_req_io,
    lsq_register.req      lsq_register_req_io,
    input curr_spec_tag_t curr_spec_tag_i,
    output logic          step_spec_tag_o
);
```

=== Issue Queue
```sv
module issue_queue (
    input logic         clk, rst,
    pipeline_reg.dst    dispatch_packet_i[ISSUE_WIDTH],
    pipeline_reg.src    issue_packet_o[ISSUE_WIDTH],
    // for insert
    input preg_status_t preg_status_i,
    // for wakeup
    input preg_wreq_t   preg_wreq_i,
    // for select
    input lsq_status_t  lsq_status_i,
    input rob_idx_t     rob_head_i,
    input logic         alu_avail_i[ALU_CNT],
    input logic         mul_avail_i[MUL_CNT],
    input logic         div_avail_i[DIV_CNT],
    input logic         bru_avail_i[BRU_CNT],
    input logic         lsu_avail_i[LSU_CNT]
);
```

=== Register Read
```sv
module reg_read (
    input logic       clk, rst,
    pipeline_reg.dst  issue_packet_i[ISSUE_WIDTH],
    // functional unit output
    pipeline_reg.src  alu_exec_packet_o[ALU_CNT],
    pipeline_reg.src  mul_exec_packet_o[MUL_CNT],
    pipeline_reg.src  div_exec_packet_o[DIV_CNT],
    pipeline_reg.src  bru_exec_packet_o[BRU_CNT],
    pipeline_reg.src  lsu_exec_packet_o[LSU_CNT],
    // physical register file access                   
    prf.rreq preg_read_io
);
```

=== Functional Units

==== ALU
```sv
module alu (
    input logic       clk, rst,
    pipeline_reg.dst  exec_packet_i,
    pipeline_reg.src  completion_packet_o,
);
```

==== Multiplication Unit
```sv
module mul (
    input logic       clk, rst,
    pipeline_reg.dst  exec_packet_i,
    pipeline_reg.src  completion_packet_o,
);
```

==== Division Unit
```sv
module div (
    input logic       clk, rst,
    pipeline_reg.dst  exec_packet_i,
    pipeline_reg.src  completion_packet_o,
);
```

==== Branch Unit
```sv
module bru (
    input logic       clk, rst,
    pipeline_reg.dst  exec_packet_i,
    pipeline_reg.src  completion_packet_o,
    br_req.src        br_req_o
);
```

==== Load Store Unit
```sv
module lsu (
    input logic       clk, rst,
    pipeline_reg.dst  exec_packet_i,
    pipeline_reg.src  completion_packet_o,
    // lsq
    lsq_sync_sig.src  lsq_sync_sig_o,
    lsq_fwd.dst       lsq_fwd_io,
    // dcache
    dcache.rreq       dcache_rreq_io,
);
```

=== Completion Buffer
```sv
module completion_buffer (
    input logic       clk, rst,
    // concurrent inputs
    pipeline_reg.dst  alu_completion_i[ALU_CNT],
    pipeline_reg.dst  mul_completion_i[MUL_CNT],
    pipeline_reg.dst  div_completion_i[DIV_CNT],
    pipeline_reg.dst  bru_completion_i[BRU_CNT],
    pipeline_reg.dst  lsu_completion_i[LSU_CNT],
    // output
    pipeline_reg.src completion_packet_o[ISSUE_WIDTH]
);
```

=== Write Back
```sv
module write_back (
    input logic         clk, rst,
    pipeline_reg.dst  completion_packet_i[ISSUE_WIDTH],
    output rob_idx_t    complete_rob_o,
    output preg_wreq_t  preg_wreq_o
);
```