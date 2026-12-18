    addi x0, x0, 42        # attempts to write 42 to x0 (must stay 0)
    add  x1, x0, x0        # EX/MEM has rd=x0: must NOT forward 42 -> x1 = 0
    addi x2, x0, 7         # x2 = 7
    addi x0, x0, 55        # attempts to write 55 to x0
    addi x10, x0, 1        # spacer so x0 write reaches MEM/WB
    add  x3, x2, x0        # MEM/WB has rd=x0: must NOT forward 55 -> x3 = 7
    sw   x2, 0(x0)         # mem[0] = 7
    lw   x0, 0(x0)         # load to x0: must NOT stall or overwrite x0
    addi x4, x0, 3         # x4 = 3 (x0 is still 0)
    ebreak