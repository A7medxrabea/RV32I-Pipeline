# Phase 3 Test 1: Spatial locality, sub-word ops, and dirty write-back
addi x1, x0, 0
addi x2, x0, 256
addi x3, x0, 512

# Fill all 4 words of line A (1 cold miss + 3 spatial hits)
addi x4, x0, 11
addi x5, x0, 22
addi x6, x0, 33
addi x7, x0, 44
sw   x4, 0(x1)
sw   x5, 4(x1)
sw   x6, 8(x1)
sw   x7, 12(x1)

# Sub-word store & load inside cached line A (all hits)
addi x8, x0, 251
sb   x8, 1(x1)
lb   x9, 1(x1)
lbu  x10, 1(x1)
addi x11, x0, 100
sub  x11, x0, x11
sh   x11, 6(x1)
lh   x12, 6(x1)
lhu  x13, 6(x1)

# Evict dirty line A from set 0 (even in 2-way cache)
addi x14, x0, 77
addi x15, x0, 88
sw   x14, 0(x2)
sw   x15, 0(x3)

# Reload line A from backing dmem to prove dirty write-back worked
lw   x16, 0(x1)
lw   x17, 4(x1)
lw   x18, 8(x1)
lw   x19, 12(x1)
ebreak
