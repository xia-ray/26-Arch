.section .text
.globl _start

_start:
    # =========================================================
    # PHASE 0: Unlock PMP for Spike
    # =========================================================
    # Set pmpaddr0 to all 1s
    li t0, -1
    csrw pmpaddr0, t0

    # Set pmpcfg0 to allow R/W/X in NAPOT mode (0x1f)
    # L=0, A=3 (NAPOT), X=1, W=1, R=1  -> 0b00011111 = 0x1f
    li t0, 0x1f
    csrw pmpcfg0, t0
    # =========================================================
    # PHASE 1: Machine Mode (M-Mode) Setup
    # =========================================================
    
    # 1. Initialize M-mode Trap Vector
    la t0, m_trap_handler
    csrw mtvec, t0

    # 2. Delegate U-Mode ECALLs to S-Mode
    # U-mode ECALL is Exception Cause 8. We set bit 8 in medeleg.
    li t0, (1 << 8)
    csrw medeleg, t0

    # 3. Prepare to drop to Supervisor Mode (S-Mode)
    # Set mstatus.MPP to 01 (S-mode is bits 12:11)
    li t0, (1 << 11)        # Set bit 11
    csrs mstatus, t0
    li t0, (1 << 12)        # Clear bit 12
    csrc mstatus, t0

    # 4. Set the return address for MRET
    la t0, s_mode_entry
    csrw mepc, t0

    # 5. Drop to S-Mode! (Triggers MRET stack pop)
    mret

    # =========================================================
    # PHASE 2: Supervisor Mode (S-Mode) Setup
    # =========================================================
.align 2
s_mode_entry:
    # 6. Initialize S-mode Trap Vector
    la t0, s_trap_handler
    csrw stvec, t0

    # 7. Prepare to drop to User Mode (U-Mode)
    # Clear sstatus.SPP to 0 (U-mode is bit 8)
    li t0, (1 << 8)
    csrc sstatus, t0

    # 8. Set the return address for SRET
    la t0, u_mode_entry
    csrw sepc, t0

    # 9. Drop to U-Mode! (Triggers SRET stack pop)
    sret

    # =========================================================
    # PHASE 3: User Mode (U-Mode) Execution
    # =========================================================
.align 2
u_mode_entry:
    # Load a recognizable value into a register
    li a0, 111 

    # 10. The Delegated Trigger
    # Trigger a U-mode ECALL (Cause 8).
    # Because we set medeleg[8] = 1, this MUST trap to s_trap_handler!
    ecall

    # We should never reach here. If we do, fail the test.
    j fail


    # =========================================================
    # PHASE 4: Supervisor Trap Handler
    # =========================================================
.align 2
s_trap_handler:
    # 11. Verify we arrived in S-mode
    # scause should be 8 (U-mode ECALL)
    csrr t1, scause
    li t2, 8
    bne t1, t2, fail

    # Load a recognizable value to show we are in the S-handler
    li a0, 222

    # 12. The Escalation Trigger
    # Trigger an S-mode ECALL (Cause 9).
    # We did NOT delegate Cause 9 in medeleg. 
    # Therefore, this MUST trap to m_trap_handler!
    ecall

    j fail

    # =========================================================
    # PHASE 5: Machine Trap Handler
    # =========================================================
.align 2
m_trap_handler:
    # 13. Verify we arrived back in M-mode
    # mcause should be 9 (S-mode ECALL)
    csrr t1, mcause
    li t2, 9
    bne t1, t2, fail

    # Success! We navigated the entire privilege stack.
    j success

success:
    li a0, 0                    # Return code 0 (Success)
    .word 0x0000006b            # Custom Good Trap instruction

fail:
    li a0, 1                    # Return code 1 (Failure)
    .word 0x0000006b            # Custom Good Trap instruction