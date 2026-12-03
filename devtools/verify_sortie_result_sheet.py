"""Compare the Godot MAP02 draw observations with the original 4BAE30 and 4BB520 instructions."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import struct

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EBP, UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

ROOT = Path(__file__).resolve().parents[1]
IMAGE = ROOT / "analysis/hermit_game.exe"
EXE_SHA256 = "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
TASK, STACK, STOP = 0x1000000, 0x1020000, 0x100f000


def native_calls(source, report, case):
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(0, 0x1000)  # Numeric helper creates a local SEH record.
    cpu.mem_map(0x400000, (len(source) + 4095) & ~4095)
    cpu.mem_write(0x400000, source)
    cpu.mem_map(TASK, 0x30000)
    cpu.mem_write(0x7a49fc, struct.pack("<I", TASK + 0x2000))
    task = bytearray(0x200)
    score = report["score"]
    members = {m["character_id"]: m for m in report["members"]}
    awards = {m["character_id"]: m["staged_total"] for m in score["characters"]}
    struct.pack_into("<3h", task, 0x34, score["grade_index"], score["time_display"], score["unit_display"])
    struct.pack_into("<3I", task, 0x3c, score["total_after"], score["total_delta"], report["old"])
    stats = ["count_field_aa", "contribution_field_ac", "status_field_ae"]
    totals = [sum(m[k] for m in members.values()) & 0xffff for k in stats]
    if totals[1] & 0x8000:
        totals[1] = 0
    struct.pack_into("<4H", task, 0x48, len(members), *totals)
    for i, role in enumerate(case["slots"]):
        if role in members:
            for offset, value in zip([0x50, 0x78, 0xa0, 0xc8], [role] + [members[role][k] for k in stats]):
                struct.pack_into("<H", task, offset + 2 * i, value)
            struct.pack_into("<I", task, 0xf0 + 4 * i, awards[role])
    for i, row in enumerate(report["items"]):
        for j, item in enumerate(row):
            struct.pack_into("<h", task, 0x140 + (i * 10 + j) * 2, item)
    cpu.mem_write(TASK, bytes(task))
    cpu.mem_write(STACK, struct.pack("<I", STOP))
    cpu.reg_write(UC_X86_REG_ESP, STACK)
    cpu.reg_write(UC_X86_REG_ECX, TASK)
    out = []

    # Intercept the texture submissions and DirectX context construction only.
    # The source builds every numeric figure, comma, glyph region and x/y itself.
    arguments = {0x4d2700: 5, 0x4d2790: 7, 0x4d2620: 7, 0x4079c0: 2,
                 0x4075e0: 0, 0x4077c0: 1, 0x407870: 2, 0x407710: 0, 0x56ce80: 0}

    def capture(emulator, address, _size, _context):
        sp = emulator.reg_read(UC_X86_REG_ESP)
        count = arguments[address]
        ret, *arg = struct.unpack(f"<{count + 1}I", emulator.mem_read(sp, 4 * (count + 1)))
        if address in (0x4d2700, 0x4d2790) and arg[0] != 0x61c320:  # OS pointer is separate.
            _, sheet, left, top, w, h = struct.unpack("<6H", emulator.mem_read(arg[0], 12))
            if address == 0x4d2790:
                left += arg[5] & 0xffff
                top += arg[6] & 0xffff
            out.append((sheet, arg[3] & 0xffff, arg[4] & 0xffff, left, top, w, h))
        elif address == 0x4079c0:
            frame = emulator.reg_read(UC_X86_REG_EBP)
            left, top, right, bottom = struct.unpack("<4H", emulator.mem_read(frame - 0x18, 8))
            out.append((1, arg[0] & 0xffff, arg[1] & 0xffff, left, top, right-left, bottom-top))
        elif address == 0x4d2620:
            color = arg[5]
            out.append(("rect", *arg[:4], f"{color & 0xffffff:06x}{color >> 24:02x}"))
        emulator.reg_write(UC_X86_REG_ESP, sp + 4 * (count + 1))
        emulator.reg_write(UC_X86_REG_EIP, ret)

    for address in arguments:
        cpu.hook_add(UC_HOOK_CODE, capture, begin=address, end=address)
    cpu.emu_start(0x4bae30, STOP, count=200000)
    if cpu.reg_read(UC_X86_REG_EIP) != STOP:
        raise RuntimeError("original result routine exceeded its instruction budget")
    return Counter(out)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("observation", type=Path)
    report = json.loads(parser.parse_args().observation.read_bytes())
    source = IMAGE.read_bytes()
    if hashlib.sha256(source).hexdigest() != EXE_SHA256:
        raise ValueError("source executable identity")
    for i, case in enumerate(report["cases"]):
        got = Counter(map(tuple, case["sprites"]))
        del got["rect", 0, 0, 1024, 768, "000000ff"]  # Godot clears before drawing the opaque sheet.
        native = native_calls(source, report, case)
        if got != native:
            raise ValueError(f"case {i} extra={list((got-native).items())[:3]} missing={list((native-got).items())[:3]}")
        print(f"case {i}: {native.total()} matching sprite and shade submissions")


if __name__ == "__main__":
    main()
