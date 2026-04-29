.section .text
.globl _start

.equ PTE_V,       0x001
.equ PTE_R,       0x002
.equ PTE_W,       0x004
.equ PTE_X,       0x008
.equ PTE_U,       0x010
.equ PTE_A,       0x040
.equ PTE_D,       0x080

.equ PTE_TABLE,   PTE_V
.equ PTE_RWAD,    PTE_V | PTE_R | PTE_W | PTE_A | PTE_D
.equ PTE_RXWAD,   PTE_V | PTE_R | PTE_W | PTE_X | PTE_A | PTE_D
.equ PTE_ROAD,    PTE_V | PTE_R | PTE_A | PTE_D
.equ PTE_RWD,     PTE_V | PTE_R | PTE_W | PTE_D
.equ PTE_RWA,     PTE_V | PTE_R | PTE_W | PTE_A

.equ SATP_SV39,   0x8000000000000000
.equ MSTATUS_MPP_S, 0x0000000000000800
.equ MSTATUS_MPP_M, 0x0000000000001800

.equ CAUSE_LOAD_PAGE_FAULT,  13
.equ CAUSE_STORE_PAGE_FAULT, 15

.equ TEST_VA_BASE,       0x0000000040000000
.equ TEST_VA_VALID,      TEST_VA_BASE + 0x0000
.equ TEST_VA_INVALID,    TEST_VA_BASE + 0x1000
.equ TEST_VA_RO,         TEST_VA_BASE + 0x2000
.equ TEST_VA_NO_A,       TEST_VA_BASE + 0x3000
.equ TEST_VA_NO_D,       TEST_VA_BASE + 0x4000
.equ TEST_VA_NONCANON,   0x0000004000000000

_start:
    /*
     * Keep Spike/NEMU permissive once the test starts touching physical
     * memory through page tables.
     */
    li t0, -1
    csrw pmpaddr0, t0
    li t0, 0x1f
    csrw pmpcfg0, t0

    call setup_page_tables

    /*
     * Page faults from S-mode should land in the S trap handler so the test
     * can check scause/stval and then continue to the next probe.
     */
    li t0, (1 << CAUSE_LOAD_PAGE_FAULT) | (1 << CAUSE_STORE_PAGE_FAULT)
    csrw medeleg, t0

    la t0, m_trap_handler
    csrw mtvec, t0
    la t0, s_trap_handler
    csrw stvec, t0

    la t0, root_page_table
    srli t0, t0, 12
    li t1, SATP_SV39
    or t0, t0, t1
    csrw satp, t0

    /*
     * Enter S-mode with Sv39 enabled. The code region is identity-mapped by a
     * root-level superpage PTE, so the next fetch should keep flowing.
     */
    li t0, MSTATUS_MPP_M
    csrc mstatus, t0
    li t0, MSTATUS_MPP_S
    csrs mstatus, t0
    la t0, s_mode_entry
    csrw mepc, t0
    mret

setup_page_tables:
    /*
     * This routine calls helpers, so preserve the caller's return address
     * without relying on an initialized stack.
     */
    mv s0, ra

    la t0, root_page_table
    call clear_page
    la t0, test_l1_table
    call clear_page
    la t0, test_l0_table
    call clear_page

    /*
     * root[1] maps TEST_VA_BASE through normal 4 KiB leaves:
     * root -> level1 -> level0 -> leaf.
     */
    la t0, test_l1_table
    li t1, PTE_TABLE
    call make_pte
    la t3, root_page_table
    sd t2, 8(t3)

    la t0, test_l0_table
    li t1, PTE_TABLE
    call make_pte
    la t3, test_l1_table
    sd t2, 0(t3)

    /*
     * root[2] identity-maps 0x80000000..0xbfffffff with a 1 GiB leaf. This
     * keeps the currently executing code and test data reachable after satp.
     */
    li t0, 0x80000000
    li t1, PTE_RXWAD
    call make_pte
    la t3, root_page_table
    sd t2, 16(t3)

    /*
     * Several virtual pages point at the same physical data page. Each virtual
     * page uses different PTE flags so the test can probe permission/A/D faults
     * without rewriting PTEs and needing sfence.vma.
     */
    la t3, test_l0_table

    la t0, translated_data_page
    li t1, PTE_RWAD
    call make_pte
    sd t2, 0(t3)

    /* l0[1] deliberately remains invalid. */

    la t0, translated_data_page
    li t1, PTE_ROAD
    call make_pte
    sd t2, 16(t3)

    la t0, translated_data_page
    li t1, PTE_RWD
    call make_pte
    sd t2, 24(t3)

    la t0, translated_data_page
    li t1, PTE_RWA
    call make_pte
    sd t2, 32(t3)

    jr s0

clear_page:
    li t1, 512
1:
    sd zero, 0(t0)
    addi t0, t0, 8
    addi t1, t1, -1
    bnez t1, 1b
    ret

make_pte:
    /*
     * Input:  t0 = physical address, t1 = PTE flags.
     * Output: t2 = formatted Sv39 PTE.
     */
    srli t2, t0, 12
    slli t2, t2, 10
    or t2, t2, t1
    ret

s_mode_entry:
    /*
     * Positive test: a low virtual address should translate to the physical
     * data page and allow normal S-mode load/store.
     */
    li t0, TEST_VA_VALID
    ld t1, 0(t0)
    li t2, 0x1122334455667788
    bne t1, t2, fail

    li t2, 0x8877665544332211
    sd t2, 0(t0)
    ld t1, 0(t0)
    bne t1, t2, fail

    /*
     * Fault tests. The trap handler validates scause/stval and redirects to
     * the stored resume label. If the instruction does not fault, execution
     * falls into fail.
     */
    li t0, CAUSE_LOAD_PAGE_FAULT
    li t1, TEST_VA_INVALID
    la t2, 1f
    call expect_fault
    ld t3, 0(t1)
    j fail
1:

    li t0, CAUSE_STORE_PAGE_FAULT
    li t1, TEST_VA_RO
    la t2, 2f
    call expect_fault
    sd t3, 0(t1)
    j fail
2:

    li t0, CAUSE_LOAD_PAGE_FAULT
    li t1, TEST_VA_NO_A
    la t2, 3f
    call expect_fault
    ld t3, 0(t1)
    j fail
3:

    li t0, CAUSE_STORE_PAGE_FAULT
    li t1, TEST_VA_NO_D
    la t2, 4f
    call expect_fault
    sd t3, 0(t1)
    j fail
4:

    li t0, CAUSE_LOAD_PAGE_FAULT
    li t1, TEST_VA_NONCANON
    la t2, 5f
    call expect_fault
    ld t3, 0(t1)
    j fail
5:

    ld t0, expected_pending
    bnez t0, fail
    j success

expect_fault:
    /*
     * Input: t0 = expected scause, t1 = expected stval, t2 = resume PC.
     */
    sd t0, expected_cause, t3
    sd t1, expected_tval, t3
    sd t2, expected_resume, t3
    li t0, 1
    sd t0, expected_pending, t3
    ret

s_trap_handler:
    ld t0, expected_pending
    beqz t0, fail

    csrr t0, scause
    ld t1, expected_cause
    bne t0, t1, fail

    csrr t0, stval
    ld t1, expected_tval
    bne t0, t1, fail

    sd zero, expected_pending, t0
    ld t0, expected_resume
    csrw sepc, t0
    sret

m_trap_handler:
    j fail

success:
    li a0, 0
    .word 0x0000006b

fail:
    li a0, 1
    .word 0x0000006b

.section .data
.balign 4096
translated_data_page:
    .dword 0x1122334455667788
    .skip 4096 - 8

.balign 8
expected_pending:
    .dword 0
expected_cause:
    .dword 0
expected_tval:
    .dword 0
expected_resume:
    .dword 0

.section .bss
.balign 4096
root_page_table:
    .skip 4096
.balign 4096
test_l1_table:
    .skip 4096
.balign 4096
test_l0_table:
    .skip 4096
