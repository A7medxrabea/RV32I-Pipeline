      addi x5, x0, 256
      addi x6, x0, 512
      addi x7, x0, 7
      addi x9, x0, 9
      sw   x7, 0(x5)
      sw   x9, 0(x6)
      addi x8, x0, 8
loop: lw   x10, 0(x5)
      lw   x11, 0(x6)
      addi x8, x8, -1
      bne  x8, x0, loop
      ebreak
