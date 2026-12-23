      addi x1, x0, 5
      addi x2, x1, 1          # operand A from EX/MEM
      addi x3, x0, 7
      add  x4, x0, x3         # operand B from EX/MEM
      addi x5, x0, 9
      nop
      addi x6, x5, 1          # operand A from MEM/WB
      addi x7, x0, 3
      nop
      add  x8, x0, x7         # operand B from MEM/WB
      addi x20, x0, 256
      sw   x6, 0(x20)
      lw   x9, 0(x20)
      add  x10, x9, x9        # load-use stall
      addi x11, x0, 0
      addi x12, x0, 3
loop: addi x11, x11, 1
      bne  x11, x12, loop     # taken twice, then not taken
      beq  x0, x0, skip       # always taken
      addi x13, x0, 99        # skipped
skip: bne  x0, x0, never      # never taken
      jal  x14, over
never: addi x15, x0, 99       # skipped
over: ebreak
