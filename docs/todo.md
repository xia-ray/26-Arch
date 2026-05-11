# TODO

# Lab5

## Requirement Checklist
* [x] Support `MRET` and route it through the exception-return flow.
* [x] Support `ECALL` as an exception that traps to `MTVEC`.
* [x] Track the current privilege level and expose it to difftest with RISC-V privilege encodings.
* [x] Start the CPU in M mode after reset.
* [x] On `mret`, redirect to `MEPC`, flush younger pipeline work, restore privilege from `MPP`, set `MIE = MPIE`, set `MPIE = 1`, and clear `MPP` to U mode.
* [x] On `ecall`, redirect to `MTVEC`, flush younger pipeline work, enter M mode, save the trapping PC to `MEPC`, set `MCAUSE` to the privilege-specific ecall cause, set `MPIE = MIE`, clear `MIE`, and save previous privilege into `MPP`.
* [x] Implement `satp` with `mode`, `asid`, and `ppn` fields.
* [x] Enable address translation only when the effective privilege mode is not M mode and `satp.mode == 8`.
* [x] Support Sv39 page-table walks for instruction fetch and data memory access through the unified MMU path.
* [x] Pass `make test-lab5`.
* [ ] Run the Lab5 design on board and capture the UART output for the report.
* [ ] Add Vivado/on-board output evidence to `docs/report.pdf`.
* [ ] Run `make handin` and submit only the generated zip from `docs`.

## Bonus / Extra Correctness
* [x] Support Sv39 superpage leaves at upper levels.

## Follow-Up / Cleanup
* [ ] Decide whether to keep `SFENCE.VMA` as a legal no-op for Lab5 submission or complete a real implementation before handin.
* [ ] Add a `flush` input to `vsrc/src/mmu_tlb.sv`.
* [ ] Clear all TLB entries when `rst || flush`.
* [ ] Pass the TLB flush signal from `mmu_frontend` to both ITLB and DTLB instances.
* [ ] Add a `tlb_flush` input to `mmu.sv` and wire it into `mmu_frontend`.
* [ ] Add an architectural `sfence.vma` operation bit in the decode/pipeline metadata instead of treating it only as a legal no-op.
* [ ] Propagate the `sfence.vma` operation through the pipeline and assert TLB flush only when the instruction is valid, non-suppressed, and committed.
* [ ] Flush or restart younger pipeline work after a committed `sfence.vma`, because younger fetches or memory operations may have used stale translations.
* [ ] Conservatively flush ITLB and DTLB on accepted `satp` writes, since the current TLB tags contain VPN only and do not include ASID or root page-table PPN.
* [ ] Optionally add ASID/root-PPN tagging to TLB entries if avoiding full flushes on every address-space switch becomes important.
* [ ] Optional precision improvement: honor `sfence.vma` `rs1` and `rs2` operands for selective flushes. For this single-hart lab core, full flush is simpler and safer.

## Implementation Steps

### 1. Define Project Scope
* [ ] Write a short project statement: inspect an input RISC-V executable, profile its workload characteristics, and automatically generate a best-fit CPU configuration.
* [ ] Decide the first supported executable formats:
  * [ ] Raw `.bin` images from `ready-to-run`.
  * [ ] ELF files, if `riscv64-unknown-elf-objdump` or similar tools are available.
* [ ] Define the baseline CPU configuration as the current RTL behavior so generated configurations can be compared against it.
* [ ] Decide the first optimization goal:
  * [ ] Maximize IPC / minimize cycle count.
  * [ ] Minimize hardware cost while preserving acceptable performance.
  * [ ] Balance performance and hardware cost with a weighted score.

### 2. Build Static Workload Analyzer
* [ ] Add `tools/profile_workload.py`.
* [ ] Parse instruction words from a `.bin` file using the same base address convention as the simulator.
* [ ] Optionally parse ELF files by calling `objdump` or `readelf`.
* [ ] Classify instructions into workload classes:
  * [ ] Integer ALU.
  * [ ] Load.
  * [ ] Store.
  * [ ] Conditional branch.
  * [ ] Jump / call / return.
  * [ ] Multiply.
  * [ ] Divide / remainder.
  * [ ] CSR / system.
  * [ ] Trap / custom.
  * [ ] Illegal or unsupported.
* [ ] Compute static metrics:
  * [ ] Total instruction count.
  * [ ] Instruction-class percentages.
  * [ ] Branch density.
  * [ ] Memory-access density.
  * [ ] M-extension usage.
  * [ ] CSR/system usage.
  * [ ] Backward-branch count as a loop proxy.
* [ ] Save static results to `build/profiles/<program>.json`.

### 3. Add Dynamic Performance Counters
* [ ] Add a small performance counter block under `VERILATOR` or behind a config flag.
* [ ] Reuse existing `cycleCnt` and `instrCnt` in `vsrc/src/core.sv`.
* [ ] Count commit-stage instruction classes.
* [ ] Count branch redirects and trap redirects.
* [ ] Count flush/suppress events.
* [ ] Count stall cycles by source:
  * [ ] EX stall from multiplication/division.
  * [ ] LS stall from memory access.
  * [ ] Load-use hazard stall.
  * [ ] CSR hazard stall.
  * [ ] MMU busy / page-table-walk stall, if exposed.
* [ ] Count memory behavior:
  * [ ] Load count.
  * [ ] Store count.
  * [ ] Misaligned access exceptions.
  * [ ] Instruction fetch wait cycles.
  * [ ] Data memory wait cycles.
* [ ] Dump counters when `io_perfInfo_dump` is asserted.
* [ ] Reset counters when `io_perfInfo_clean` is asserted.
* [ ] Emit a machine-readable profile file, preferably JSON or CSV.

### 4. Define Profile Schema
* [ ] Define one JSON schema shared by static and dynamic profiling.
* [ ] Include metadata:
  * [ ] Program path.
  * [ ] Profile timestamp.
  * [ ] Git commit, if available.
  * [ ] Baseline or generated config name.
* [ ] Include static metrics from the analyzer.
* [ ] Include dynamic metrics from simulation:
  * [ ] Cycles.
  * [ ] Committed instructions.
  * [ ] IPC.
  * [ ] Stall breakdown.
  * [ ] Branch redirect rate.
  * [ ] Memory wait rate.
* [ ] Include derived recommendations inputs:
  * [ ] Arithmetic intensity.
  * [ ] Memory intensity.
  * [ ] Control-flow intensity.
  * [ ] Long-latency-operation intensity.

### 5. Create Generated CPU Config
* [ ] Add `tools/gen_cpu_config.py`.
* [ ] Generate `vsrc/include/generated/cpu_config.svh`.
* [ ] Keep generated defaults identical to the current CPU behavior.
* [ ] Include generated parameters for:
  * [ ] Multiplier latency / implementation mode.
  * [ ] Divider implementation mode.
  * [ ] Branch prediction mode.
  * [ ] Instruction buffer enable/depth.
  * [ ] Memory burst length.
  * [ ] Optional hazard bypass improvements.
  * [ ] Optional debug/performance counter enable.
* [ ] Add a generated config summary file at `build/generated/<program>-config.json`.
* [ ] Make the generator deterministic so the same profile always produces the same config.

### 6. Wire Config Into RTL
* [ ] Include the generated config from `vsrc/include/config.sv`, with safe fallback defaults if the generated file is absent.
* [ ] Parameterize `multiplication_unit.CYCLE`.
* [ ] Add divider configuration:
  * [ ] Baseline iterative divider.
  * [ ] Faster divider variant, if time allows.
  * [ ] Optional no-divider mode only if unsupported instructions are handled cleanly.
* [ ] Add branch configuration:
  * [ ] Baseline predict-not-taken behavior.
  * [ ] Static backward-taken / forward-not-taken predictor.
  * [ ] Optional tiny branch target buffer, if time allows.
* [ ] Add fetch configuration:
  * [ ] Baseline single instruction fetch.
  * [ ] Small instruction buffer.
* [ ] Add memory configuration:
  * [ ] Tune `AXI_BURST_NUM`.
  * [ ] Optional instruction/data arbitration priority.
* [ ] Keep all new knobs individually disableable for debugging.

### 7. Implement Recommendation Heuristics
* [ ] Start with explainable rules instead of machine learning.
* [ ] If multiply/divide instructions or EX stall cycles are high, choose faster M-extension units.
* [ ] If branch density or redirect rate is high, enable branch prediction.
* [ ] If instruction fetch wait cycles are high, enable instruction buffering or larger bursts.
* [ ] If data memory wait cycles are high, tune memory-side parameters.
* [ ] If CSR/MMU activity is high, avoid risky trimming and keep conservative hazard handling.
* [ ] If a workload has little M-extension usage, choose smaller/slower mul/div units.
* [ ] Emit a human-readable explanation for every generated choice.

### 8. Add Makefile Workflow
* [ ] Add `make profile TEST_BIN=...` to run static and dynamic profiling.
* [ ] Add `make gen-config PROFILE=...` to generate `cpu_config.svh`.
* [ ] Add `make tune TEST_BIN=...` to profile, generate config, rebuild, run, and summarize.
* [ ] Add `make compare-config TEST_BIN=...` to run baseline and generated configs side by side.
* [ ] Store artifacts under `build/profiles` and `build/generated`.
* [ ] Make sure normal lab targets still work with default config.

### 9. Verification Plan
* [ ] Run all existing functional tests after each RTL knob is introduced.
* [ ] Run difftest on every generated configuration.
* [ ] Compare generated configs against the baseline on:
  * [ ] `ready-to-run/lab1/lab1-test.bin`.
  * [ ] `ready-to-run/lab2/lab2-test.bin`.
  * [ ] `ready-to-run/lab3/lab3-test.bin`.
  * [ ] `ready-to-run/lab4/lab4-test.bin`.
  * [ ] `ready-to-run/lab5/kernel.bin`.
  * [ ] Custom branch-heavy benchmark.
  * [ ] Custom memory-heavy benchmark.
  * [ ] Custom arithmetic-heavy benchmark.
* [ ] Track correctness failures separately from performance regressions.
* [ ] Add small regression tests for the profiler and config generator.

### 10. Experiment Matrix
* [ ] Choose at least three representative workloads:
  * [ ] Branch-heavy.
  * [ ] Memory-heavy.
  * [ ] Arithmetic / mul-div-heavy.
* [ ] For each workload, record:
  * [ ] Static instruction mix.
  * [ ] Dynamic instruction mix.
  * [ ] Baseline cycles and IPC.
  * [ ] Generated config cycles and IPC.
  * [ ] Speedup or slowdown.
  * [ ] Hardware-cost proxy.
* [ ] Define hardware-cost proxy:
  * [ ] Simple manual score per feature, or
  * [ ] Verilator-generated module/logic proxy, or
  * [ ] Vivado synthesis area/timing if time allows.
* [ ] Present results in a table for the final report.

### 11. Final Report
* [ ] Explain the motivation: workload-aware CPU customization.
* [ ] Describe the existing baseline pipeline.
* [ ] Describe static and dynamic profiling.
* [ ] Document every configurable CPU knob.
* [ ] Explain the recommendation heuristic.
* [ ] Show end-to-end workflow:
  * [ ] Input executable.
  * [ ] Profile JSON.
  * [ ] Generated CPU config.
  * [ ] Rebuilt simulator.
  * [ ] Performance comparison.
* [ ] Include correctness evidence from difftest.
* [ ] Include performance tables and analysis.
* [ ] Discuss limitations and future work.

## Optimization Backlog
* [ ] Zero multiplication shortcut.
* [ ] Division optimization.
* [ ] Static branch prediction.
* [ ] Tiny branch target buffer.
* [ ] Instruction buffer.
* [ ] ICache and DCache.
* [ ] Instruction fusion / macro instruction.
* [ ] Register mapping.
* [ ] Out-of-order execution.
