      addi x1, x0, 0
      addi x2, x0, 50
loop: addi x1, x1, 1
      bne  x1, x2, loop
      ebreak