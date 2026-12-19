# Phase 3 Test 3: Multi-Page TLB Translation (4 KB pages 0..3)
addi x1, x0, 1024
add  x1, x1, x1
add  x1, x1, x1
add  x2, x1, x1
add  x3, x2, x1

# First touch of pages 0..3 -> 4 TLB misses
addi x4, x0, 101
addi x5, x0, 202
addi x6, x0, 303
addi x7, x0, 404
sw   x4, 0(x0)
sw   x5, 0(x1)
sw   x6, 0(x2)
sw   x7, 0(x3)

# Second touch of pages 0..3 -> 4 TLB hits
sw   x4, 16(x0)
sw   x5, 32(x1)
sw   x6, 48(x2)
sw   x7, 64(x3)

# Read back across pages 0..3 -> 4 more TLB hits
lw   x8,  0(x0)
lw   x9,  0(x1)
lw   x10, 0(x2)
lw   x11, 0(x3)
ebreak
