# Test 5: JAL/JALR link register (PC+4) and JALR target forwarding
    jal  x1, target1      # x1 = PC + 4 (4), jumps to target1
    addi x2, x0, 99       # Flushed instruction (must not execute)
target1:
    addi x3, x1, 10       # Forward x1 (4) from EX/MEM or MEM/WB -> x3 = 14
    addi x4, x0, 24       # Target address = 24 (0x18)
    jalr x5, x4, 0        # Forward x4 (24) to JALR target, x5 = PC + 4
    addi x6, x0, 88       # Flushed instruction (must not execute)
    add  x7, x5, x3       # Forward x5 -> verifies link register value
    ebreak
