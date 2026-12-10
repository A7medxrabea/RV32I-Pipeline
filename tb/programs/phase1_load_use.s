# Test 3: Load-use stalls on rs1, rs2, and back-to-back loads
    addi x1, x0, 42       # x1 = 42
    addi x2, x0, 8        # x2 = 8
    sw   x1, 0(x0)        # mem[0] = 42
    sw   x2, 4(x0)        # mem[4] = 8
    lw   x3, 0(x0)        # Load x3 = 42
    add  x4, x3, x2       # 1-cycle stall + forward x3 to rs1 -> x4 = 50
    lw   x5, 4(x0)        # Load x5 = 8
    sub  x6, x4, x5       # 1-cycle stall + forward x5 to rs2 -> x6 = 42
    ebreak
