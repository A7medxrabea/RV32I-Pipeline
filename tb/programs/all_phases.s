# ============================================================
# all_phases.s — Combined RV32I test covering Phases 0, 1, 2, 3
#   - Phase 0: Baseline ALU (lui, addi, add), sw, lw
#   - Phase 1: EX/MEM & MEM/WB forwarding (rs1 & rs2), priority,
#              x0 protection, load-use stall
#   - Phase 2: Loop branches (taken/not-taken/correct/mispredict),
#              jal/jalr, precise exception (ecall -> 0x0000_0100)
#   - Phase 3: D-Cache hit/miss/refill/dirty writeback,
#              TLB hit/miss/refill across multiple 4 KB pages
#
# Run with:
#   python3 sw/run_test.py tb/programs/all_phases.s --trap-vector 0x100
# ============================================================

# --- Phase 0: Baseline setup ---
lui  x1, 0x12345
addi x2, x0, 10
addi x3, x0, 20

# --- Phase 1: Data hazards & forwarding ---
# EX/MEM priority over MEM/WB on rs1 (x4)
addi x4, x0, 1
addi x4, x0, 2
add  x5, x4, x3          # x5 = 2 + 20 = 22 (prio_a, fwd_a_exmem, fwd_b_memwb)

# EX/MEM priority over MEM/WB on rs2 (x6)
addi x6, x0, 5
addi x6, x0, 8
add  x7, x2, x6          # x7 = 10 + 8 = 18 (prio_b, fwd_b_exmem)

# x0 protection (must stay 0)
addi x0, x0, 99
add  x8, x0, x7          # x8 = 0 + 18 = 18

# Store + load + 1-cycle load-use stall
sw   x8, 0(x0)           # VPN 0 cold TLB miss + cold D-Cache miss (dirty line)
lw   x9, 0(x0)           # TLB hit + D-Cache hit
add  x10, x9, x9         # load-use stall (1-cycle bubble) -> x10 = 36

# --- Phase 2: Branches (BHT/BTB) & Jumps (JAL/JALR) ---
addi x11, x0, 4          # loop counter
addi x12, x0, 0          # accumulator
loop:
add  x12, x12, x11
addi x11, x11, -1
bne  x11, x0, loop       # taken x3, not-taken x1 (x12 = 4+3+2+1 = 10)

jal  x13, sub_fn
jal  x0, after_sub
sub_fn:
addi x14, x0, 77
jalr x0, x13, 0
after_sub:

# --- Phase 3: Cache dirty writeback & multi-page TLB ---
# Set 0 holds dirty line at 0x000; 0x100 maps to same set 0 -> dirty WB
addi x15, x0, 256        # 0x100
sw   x14, 0(x15)         # D-Cache miss + dirty writeback + refill
lw   x16, 4(x15)         # spatial locality -> D-Cache hit

# VPN 1 (0x1000) and VPN 2 (0x2000) -> TLB misses, refills, and hits
lui  x17, 1              # 0x1000
sw   x12, 0(x17)         # TLB miss + refill (VPN 1)
lw   x18, 0(x17)         # TLB hit + D-Cache hit
lui  x19, 2              # 0x2000
sw   x12, 0(x19)         # TLB miss + refill (VPN 2)
lw   x20, 0(x19)         # TLB hit + D-Cache hit

# --- Phase 2: Precise exception (ecall -> handler at 0x0000_0100) ---
ecall
addi x21, x0, 999        # must NOT execute (squashed by trap)
ebreak

# Pad from word 35 (0x08c) to word 64 (0x100) = 29 nops
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop

handler:
addi x22, x0, 1          # trap handler marker (PC = 0x0000_0100)
ebreak
