.section .text
.option norvc
.option norelax
.globl _start

.macro PROBE_GAP
    .rept 100
        nop
    .endr
    .balign 8
.endm

_start:
    la   x20, probe_data
    la   x21, .Ljalr_target
    addi x1, x0, 1
    addi x2, x0, 2
    addi x3, x0, 3

    PROBE_GAP
probe_alu_addi:
    addi x5, x0, 17

    PROBE_GAP
probe_alu_add:
    add  x6, x1, x2

    PROBE_GAP
probe_alu_sll:
    sll  x7, x2, x1

    PROBE_GAP
probe_ls_ld:
    ld   x8, 0(x20)

    PROBE_GAP
probe_ls_sd:
    sd   x8, 8(x20)

    PROBE_GAP
probe_mul_mul:
    mul  x9, x2, x3

    PROBE_GAP
probe_mul_mulh:
    mulh x10, x2, x3

    PROBE_GAP
probe_div_divu:
    divu x11, x9, x2

    PROBE_GAP
probe_div_remu:
    remu x12, x9, x2

    PROBE_GAP
probe_br_beq_not_taken:
    beq  x1, x2, .Lbad_trap

    PROBE_GAP
probe_br_jal_next:
    jal  x0, .Ljal_target
.Ljal_target:

    PROBE_GAP
probe_br_jalr_next:
    jalr x0, 0(x21)
.Ljalr_target:

    PROBE_GAP
probe_end_trap:
    .word 0x0005006b

.Lbad_trap:
    .word 0x0000006b

.section .data
.balign 8
probe_data:
    .dword 0x1122334455667788
    .dword 0
