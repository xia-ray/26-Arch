.section .text
.globl _start

_start:
    # ----------------------------------------------------------------------
    # TEST 1: Basic Read/Write and Immediate Operations (mscratch)
    # ----------------------------------------------------------------------
    li x1, 0xDEADBEEF
    
    # csrrw: Write x1 into mscratch, read old mscratch (0x0) into x2
    csrrw x2, mscratch, x1      
    
    # csrrwi: Write immediate 31 (0x1F) into mscratch, read old (0xDEADBEEF) into x3
    csrrwi x3, mscratch, 31     

    # ----------------------------------------------------------------------
    # TEST 2: Set and Clear Bits (csrrs / csrrc)
    # ----------------------------------------------------------------------
    # Your mstatus only implements bits 3, 7, 11, and 12.
    li x4, 0x1808               # Binary: 0001 1000 0000 1000 (Bits 3, 11, 12 are 1)
    
    # Pure write: Set mstatus to 0x1808 (x0 discards the read)
    csrrw x0, mstatus, x4       
    
    li x5, 0x1800               # Mask to clear bits 11 and 12
    
    # csrrc: Read 0x1808 into x6. Clear bits 11 and 12 in mstatus. 
    # mstatus should now be 0x0008.
    csrrc x6, mstatus, x5       

    # ----------------------------------------------------------------------
    # TEST 3: Hardware Protection & WARL Masks
    # ----------------------------------------------------------------------
    # Try to set bit 2 (Immediate 4) of mstatus using csrrsi.
    # Bit 2 is strictly reserved in all RISC-V privilege modes.
    # Both the RTL and the Emulator MUST ignore this write.
    csrrsi x7, mstatus, 4
    
    # Read mstatus back into x8. It should STILL be 0x0008, proving WARL works.
    csrrs x8, mstatus, x0       

    ## Try to write to mhartid (Read-Only hardware ID)
    #li x9, 0xFF
    #csrrw x0, mhartid, x9
    #
    ## Read mhartid into x10. It should still be 0x0, proving read-only works.
    #csrrs x10, mhartid, x0      

    # ----------------------------------------------------------------------
    # TEST 4: The Hazard Detection Look-Ahead Stall
    # ----------------------------------------------------------------------
    # Write a new value to mepc
    li x11, 0x100
    csrrw x0, mepc, x11
    
    # IMMEDIATELY read it back. 
    # The HDU must stall this instruction in the ID stage until the csrrw commits!
    # If the stall fails, x12 will read 0x0 (the stale value).
    # If the stall works, x12 will correctly read 0x100.
    csrrs x12, mepc, x0

    # ----------------------------------------------------------------------
    # END: Difftest Trap
    # ----------------------------------------------------------------------
    li a0, 0                    # Return code 0 (Success)
    .word 0x0000006b            # Custom Good Trap instruction