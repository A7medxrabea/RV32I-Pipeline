    addi x1, x0, 10        # x1 = 10
    addi x2, x0, 3         # x2 = 3
    sub  x3, x1, x2        # EX/MEM->EX on rs2 (x2=3), MEM/WB->EX on rs1 (x1=10) -> x3 = 7
    sub  x4, x3, x2        # EX/MEM->EX on rs1 (x3=7) -> x4 = 4
    add  x5, x1, x4        # EX/MEM->EX on rs2 (x4=4) -> x5 = 14
    sw   x5, 0(x0)         # EX/MEM->EX on store data (x5=14) -> mem[0] = 14
    ebreak