      addi x5, x0, 256        # p = start of array
      addi x6, x0, 320        # end = start + 64 bytes
      addi x7, x0, 1
fill: sw   x7, 0(x5)
      addi x7, x7, 1
      addi x5, x5, 4
      bne  x5, x6, fill
      addi x10, x0, 0         # sum
      addi x11, x0, 3         # passes
pass: addi x5, x0, 256
sum:  lw   x13, 0(x5)
      add  x10, x10, x13
      addi x5, x5, 4
      bne  x5, x6, sum
      addi x11, x11, -1
      bne  x11, x0, pass
      ebreak
