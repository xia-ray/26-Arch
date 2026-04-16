.section .text
.globl _start

_start:
    # 1. Initialize the Trap Vector (mtvec)
    # Tell the CPU where to jump when an exception occurs.
    la t0, trap_handler
    csrw mtvec, t0

    # 2. Normal Execution
    # Load a recognizable value into a register to view in waveforms
    li a0, 42       

    # 3. The Trigger
    # This should flush the pipeline, write to mepc/mcause, and jump to mtvec.
    ecall           

    # 4. The Return Point
    # If MRET works correctly, execution resumes here.
    li a0, 100      

end:
    # Infinite loop to gracefully end the simulation
    j end           

# ---------------------------------------------------------
# Trap Handler
# ---------------------------------------------------------
.align 2
trap_handler:
    # 5. Verify the Cause
    # mcause should contain 11 (Environment call from M-mode)
    csrr t1, mcause 

    # 6. The MEPC Increment (CRITICAL)
    # ecall traps with mepc pointing exactly at the ecall instruction.
    # If we just call MRET, we will jump back to ecall and infinitely loop!
    # We must manually advance mepc by 4 bytes (1 instruction) in software.
    csrr t2, mepc
    addi t2, t2, 4
    csrw mepc, t2

    # 7. The Hardware Return
    # This should pop the mstatus stack and jump to the modified mepc.
    mret