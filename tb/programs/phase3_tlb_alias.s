# Phase 3 Test 4: VA->PA Aliasing (VPN 0 and VPN 4 -> PPN 0)
addi x1, x0, 1024
add  x1, x1, x1
add  x1, x1, x1
add  x2, x1, x1
add  x2, x2, x2
addi x4, x0, 123
sw   x4, 0(x0)
lw   x5, 0(x2)
ebreak
