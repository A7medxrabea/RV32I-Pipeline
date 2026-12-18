    addi x1, x0, 1         # older write to x1 (= 1) -> in MEM/WB when add reaches EX
    addi x1, x0, 99        # newer write to x1 (= 99) -> in EX/MEM when add reaches EX
    add  x2, x1, x0        # MUST pick 99, not 1 -> x2 = 99
    addi x3, x0, 5         # older write to x3 (= 5)
    addi x3, x0, 12        # newer write to x3 (= 12)
    sub  x4, x0, x3        # double hazard on rs2 -> MUST pick 12 -> x4 = -12
    ebreak