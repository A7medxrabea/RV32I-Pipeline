# Test 2: x0 protection — writes to x0 must never forward non-zero values
    addi x0, x0, 99       # Attempt write to x0 (must remain 0)
    addi x1, x0, 7        # Must read x0 = 0 (not 99) -> x1 = 7
    add  x0, x1, x1       # Attempt write 14 to x0
    add  x2, x0, x1       # EX/MEM has rd=x0; must not forward 14 -> x2 = 7
    ebreak
