addi x1, x0, 1024
add  x1, x1, x1
add  x1, x1, x1
add  x2, x1, x1
add  x2, x2, x2
add  x3, x2, x2
add  x3, x3, x2
addi x4, x0, 42
sw   x4, 0(x0)
lw   x5, 0(x3)
addi x6, x0, 99
sw   x6, 0(x3)
addi x7, x0, 88
ebreak
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
handler:
addi x10, x0, 1
ebreak
