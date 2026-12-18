addi x1, x0, 1
addi x2, x0, 1
nop
nop
nop
beq x1, x2, skip    # taken
.word 0xFFFFFFFF    # wrong path: gets flushed, no trap
nop
skip:
addi x3, x0, 7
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
nop
nop
nop
nop
handler:
addi x10, x0, 1
ebreak
