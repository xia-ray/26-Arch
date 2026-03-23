# Cross-compiler prefix
PREFIX  ?= riscv64-unknown-elf-
CC      = $(PREFIX)gcc
OBJCOPY = $(PREFIX)objcopy
OBJDUMP = $(PREFIX)objdump

# Compilation flags for bare-metal execution at 0x80000000
CFLAGS  = -nostdlib -fno-builtin -march=rv64g -mabi=lp64 -Ttext=0x80000000

# Find all .S files and define target filenames
SRCS    = $(wildcard *.S)
ELFS    = $(SRCS:.S=.elf)
BINS    = $(SRCS:.S=.bin)
DUMPS   = $(SRCS:.S=.txt)

.PHONY: all clean

# Default target builds everything
all: $(BINS) $(DUMPS)

# 1. Assemble & Link
%.elf: %.S
	$(CC) $(CFLAGS) $< -o $@

# 2. Extract Binary
%.bin: %.elf
	$(OBJCOPY) -O binary $< $@

# 3. Generate Disassembly (Dump)
%.txt: %.elf
	$(OBJDUMP) -d $< > $@

# Clean up generated files
clean:
	rm -f *.elf *.bin *.txt