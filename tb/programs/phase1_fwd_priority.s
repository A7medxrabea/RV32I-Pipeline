# Test 1: Double RAW hazard — EX/MEM must take priority over MEM/WB
    addi x1, x0, 10       # x1 = 10
    addi x1, x0, 20       # x1 = 20 (newer write in EX/MEM when next instr is in EX)
    addi x2, x1, 5        # Must forward 20 from EX/MEM (not 10 from MEM/WB) -> x2 = 25
    add  x3, x1, x2       # EX/MEM on x2 (25), MEM/WB on x1 (20) -> x3 = 45
    ebreak
