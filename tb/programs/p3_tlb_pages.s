      li   x5, 4096
      li   x6, 8192
      li   x7, 12288
      addi x10, x0, 11
      addi x11, x0, 22
      addi x12, x0, 33
      addi x13, x0, 44
      sw   x10, 0(x0)
      sw   x11, 0(x5)
      sw   x12, 0(x6)
      sw   x13, 0(x7)
      lw   x14, 0(x0)
      lw   x15, 0(x5)
      lw   x16, 0(x6)
      lw   x17, 0(x7)
      ebreak
