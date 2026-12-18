    addi x1, x0, 12        # x1 = 12
    addi x2, x0, 5         # x2 = 5
    sw   x1, 0(x0)         # mem[0] = 12
    sw   x2, 4(x0)         # mem[4] = 5
    lw   x3, 0(x0)         # load x3 = 12
    add  x4, x3, x2        # load-use on rs1 (1-cycle stall + MEM/WB fwd) -> x4 = 17
    lw   x5, 4(x0)         # load x5 = 5
    sub  x6, x1, x5        # load-use on rs2 (1-cycle stall + MEM/WB fwd) -> x6 = 7
    lw   x7, 0(x0)         # load x7 = 12
    sw   x7, 8(x0)         # load-use on store data rs2 (1-cycle stall + MEM/WB fwd) -> mem[8] = 12
    lw   x8, 8(x0)         # verify mem[8] == 12 -> x8 = 12
    ebreak