# TODO

## Project Upgrades

### OoO Arch

* [ ] Clean up old 5-stage pipeline leftovers.
  * [ ] Remove stale stage includes and references to IF/ID/EX/LS/WB pipeline modules.
  * [ ] Replace pipeline register structs with OoO structs.
  * [ ] Remove forwarding/hazard-unit assumptions replaced by PRF wakeup and ROB commit.
  * [ ] Keep reusable ISA, ALU, BRU, LSU, CSR, MMU, exception, and bus definitions.
* [ ] Define OoO base parameters.
  * [ ] Single fetch/decode/rename/dispatch/issue/commit width.
  * [ ] 64 physical integer registers.
  * [ ] 16 or 32 ROB entries.
  * [ ] 8 or 16 centralized issue queue entries.
  * [ ] 8-entry load queue and 8-entry store queue.
* [ ] Implement physical-register-file rename core.
  * [ ] Physical register file with ready bits.
  * [ ] Rename map table.
  * [ ] Free list.
  * [ ] Source physical register lookup.
  * [ ] Destination physical register allocation.
  * [ ] Old physical destination tracking for commit-time freeing.
* [ ] Implement ROB.
  * [ ] Allocate one ROB entry per dispatched instruction.
  * [ ] Track PC, instruction, destination registers, completion, exception/trap state, and redirect metadata.
  * [ ] Commit only the oldest completed instruction.
  * [ ] Drive Difftest commit from ROB commit.
  * [ ] Flush and recover on branch redirect, exception, trap, or interrupt.
* [ ] Implement centralized issue queue.
  * [ ] Dispatch renamed uops into the queue.
  * [ ] Track source readiness through PRF ready bits and writeback wakeup.
  * [ ] Select oldest ready uop.
  * [ ] Issue to ALU/BRU/CSR/MUL/DIV/LSU execution paths.
* [ ] Implement basic LSQ.
  * [ ] Track load/store address and data readiness.
  * [ ] Commit stores in ROB order.
  * [ ] Allow loads when older stores are resolved.
  * [ ] Forward from older matching stores when possible.
  * [ ] Stall loads behind ambiguous older stores.
* [ ] Implement precise recovery and architectural state.
  * [ ] Apply register, CSR, memory, exception, and interrupt effects only at commit.
  * [ ] Restore rename state on flush.
  * [ ] Ensure wrong-path instructions never commit or update architectural state.
* [ ] Verify base OoO core.
  * [ ] Verilator compile/syntax check.
  * [ ] Arithmetic dependency tests.
  * [ ] Branch redirect and flush tests.
  * [ ] Load/store ordering and forwarding tests.
  * [ ] CSR, exception, trap, and MMU tests.
  * [ ] Existing lab tests from lab1 through lab5.

### Optimizations

* [ ] Branch prediction.
  * [ ] static BTFNT predictor
  * [ ] 2-bit branch history table
  * [ ] gshare predictor
  * [ ] branch target buffer
  * [ ] return address stack
  * [ ] small fetch queue / instruction buffer
  * [ ] earlier branch target calculation
  * [ ] Dual fetching.
* Decode / Issue
  * [ ] instruction queue between fetch and decode
  * [ ] decode-stage branch compare for simple branches
  * [ ] better immediate/control predecode
  * [ ] simple macro recognition, e.g. call/return identification
* Execution
  * [ ] pipelined multiplier
  * [ ] iterative divider with stall accounting
  * [ ] separate multiply/divide unit
  * [ ] simple scoreboard for long-latency results
  * [ ] early branch comparison
  * [ ] faster forwarding paths
* Memory
  * [ ] small direct-mapped I-cache
  * [ ] small direct-mapped D-cache
  * [ ] 2-way set associative cache
  * [ ] write buffer / store buffer
  * [ ] load-after-store forwarding from store buffer
  * [ ] non-blocking or semi-non-blocking D-cache, simplified
  * [ ] critical-word-first refill, optional
* MMU
  * [ ] separate iTLB and dTLB
  * [ ] configurable TLB size
  * [ ] set-associative or fully associative TLB
  * [ ] small page-walk cache
  * [ ] selective TLB flush
  * [ ] ASID support if not already present
* Writeback
  * [ ] faster trap entry
  * [ ] faster mret/sret path
  * [ ] better CSR pipeline handling
  * [ ] less aggressive full-pipeline flushing
  * [ ] interrupt sampling policy
  * [ ] selective invalidation on traps
* [ ] Instruction Fusion
* [ ] Pipeline Stage Splitting (IF & MEM)

## Project Scope Definition

* [ ] Project Statement
* [ ] Decide project workflow: binary -> optimization target -> architecture config
* [ ] Define evaluation metrics.

...
