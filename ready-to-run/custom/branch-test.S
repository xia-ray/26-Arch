.section .text
.globl _start

_start:
    # --------------------------------------------------
    # TEST 1: BEQ (Taken)
    # --------------------------------------------------
    addi x1, x0, 5       # x1 = 5
    addi x2, x0, 5       # x2 = 5
    beq  x1, x2, 1f      # 5 == 5, so branch MUST be taken
    
    # If your flush fails, this instruction leaks into the EXU!
    addi x3, x0, 99      # x3 = 99 (BAD)

1:  # Target 1
    # --------------------------------------------------
    # TEST 2: BNE (Taken)
    # --------------------------------------------------
    addi x4, x0, 10      # x4 = 10
    bne  x1, x4, 2f      # 5 != 10, so branch MUST be taken
    
    addi x3, x0, 99      # x3 = 99 (BAD)

2:  # Target 2
    # --------------------------------------------------
    # TEST 3: JAL (Jump and Link)
    # --------------------------------------------------
    jal  x5, 3f          # Jump forward, save return address to x5
    
    addi x3, x0, 99      # x3 = 99 (BAD)

3:  # Target 3
    # --------------------------------------------------
    # TEST 4: JALR and AUIPC
    # --------------------------------------------------
    # 'la' expands to AUIPC + ADDI to calculate the exact address of 4f
    la   x6, 4f          
    jalr x0, 0(x6)       # Jump exactly to 4f!

    addi x3, x0, 99      # x3 = 99 (BAD)

    # --------------------------------------------------
    # END: Graceful Exit
    # --------------------------------------------------
4:  # Target 4
    addi x10, x0, 0      # Set exit code to 0 (Success!)
    .word 0x0000006b     # Custom TRAP instruction (opcode 1101011)