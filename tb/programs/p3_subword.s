      addi x5, x0, 256
      lw   x1, 0(x5)          # miss: line is now cached
      addi x2, x0, 170
      addi x3, x0, 1234
      sb   x2, 1(x5)          # byte store that hits the cache
      sh   x3, 2(x5)          # half store that hits the cache
      lw   x4, 0(x5)
      lbu  x6, 1(x5)
      lb   x7, 1(x5)
      lhu  x8, 2(x5)
      lh   x9, 2(x5)
      addi x10, x0, -1
      sw   x10, 4(x5)
      lw   x11, 4(x5)
      lb   x12, 7(x5)
      addi x13, x0, 512
      lw   x14, 0(x13)        # same cache row: evicts the line
      lw   x15, 0(x5)         # reload from memory: must still equal x4
      ebreak
