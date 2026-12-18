#!/usr/bin/env python3
"""Writes trap tests into tb/programs/: main code, nops up to 0x100, then a handler."""
TRAP_ADDR = 0x100
DEFAULT_HANDLER = ["addi x10, x0, 1", "ebreak"]

def words(lines):
    n = 0
    for l in lines:
        l = l.split("#")[0].strip()
        if l and not l.endswith(":"):
            n += 1
    return n

def build(name, main, handler=DEFAULT_HANDLER):
    pad = TRAP_ADDR // 4 - words(main)
    assert pad >= 0, "main code too long"
    lines = main + ["nop"] * pad + ["handler:"] + handler
    with open(f"tb/programs/{name}.s", "w") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote", name)

build("trap_ecall", [
    "addi x1, x0, 5", "addi x2, x0, 7", "nop", "nop", "nop",
    "ecall",
    "addi x3, x0, 99     # must NOT run",
    "ebreak"])

build("trap_illegal", [
    "addi x1, x0, 5", "nop", "nop", "nop",
    ".word 0xFFFFFFFF    # illegal instruction",
    "addi x3, x0, 99     # must NOT run",
    "ebreak"])

build("trap_misaligned_load", [
    "addi x1, x0, 257    # 257 is not a multiple of 4",
    "nop", "nop", "nop",
    "lw x2, 0(x1)",
    "addi x3, x0, 99     # must NOT run",
    "ebreak"])

build("trap_misaligned_store", [
    "addi x1, x0, 257", "addi x2, x0, 85", "nop", "nop", "nop",
    "sw x2, 0(x1)        # must NOT write memory",
    "addi x3, x0, 99     # must NOT run",
    "ebreak"],
    handler=["lw x5, 256(x0)   # reads back the area: must still be 0", "ebreak"])

# a bad instruction on the WRONG path of a taken branch must NOT trap
build("trap_wrong_path", [
    "addi x1, x0, 1", "addi x2, x0, 1", "nop", "nop", "nop",
    "beq x1, x2, skip    # taken",
    ".word 0xFFFFFFFF    # wrong path: gets flushed, no trap",
    "nop",
    "skip:",
    "addi x3, x0, 7",
    "ebreak"])