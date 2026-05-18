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
