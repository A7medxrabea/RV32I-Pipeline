# Test 4: Store data (rs2) and base address (rs1) forwarding
    addi x1, x0, 16       # Base address = 16
    addi x2, x0, 123      # Value to store = 123
    sw   x2, 0(x1)        # EX/MEM fwd on rs2 (x2), MEM/WB fwd on rs1 (x1) -> mem[16] = 123
    lw   x3, 0(x1)        # Load back mem[16] -> x3 = 123
    addi x4, x3, 1        # Load-use stall + forward -> x4 = 124
    ebreak
