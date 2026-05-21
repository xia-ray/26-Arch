# TODO

## Project Upgrades

### Features

* [ ] Implement `sfence.vma`.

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