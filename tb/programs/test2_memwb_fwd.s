    addi x1, x0, 20        # x1 = 20
    addi x10, x0, 1        # spacer instruction (1 cycle gap)
    add  x2, x1, x0        # MEM/WB->EX on rs1 (x1=20) -> x2 = 20
    addi x11, x0, 2        # spacer instruction (1 cycle gap)
    sub  x3, x11, x2       # MEM/WB->EX on rs2 (x2=20), EX/MEM->EX on rs1 (x11=2) -> x3 = -18
    ebreak