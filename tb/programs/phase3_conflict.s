# Phase 3 Test 2: Set-0 Conflict Benchmark (Direct-Mapped vs 2-Way LRU)
# 0x000 and 0x100 both map to set 0 (16 sets * 16B = 256B stride)
addi x1, x0, 0
addi x2, x0, 256
addi x3, x0, 0
addi x4, x0, 10
loop:
lw   x5, 0(x1)
addi x5, x5, 1
sw   x5, 0(x1)
lw   x6, 0(x2)
addi x6, x6, 2
sw   x6, 0(x2)
addi x3, x3, 1
bne  x3, x4, loop
lw   x7, 0(x1)
lw   x8, 0(x2)
ebreak
