"""Replay the original HUD clock renderer and compare the guest's actual digit pixels."""
import argparse
import hashlib
import io
from pathlib import Path
import struct
from zipfile import ZipFile

import numpy as np
from PIL import Image
from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_ESP, UC_X86_REG_EIP

SOURCE = Path(__file__).resolve().parents[1] / "analysis/hermit_game.exe"
SHA = "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
TASK, STACK, STOP = 0x1000000, 0x1190000, 0x1191000


def original_renderer():
    source = SOURCE.read_bytes()
    if hashlib.sha256(source).hexdigest() != SHA:
        raise ValueError("unexpected original image")
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(0x400000, 0x600000)
    cpu.mem_write(0x400000, source)
    cpu.mem_map(TASK, 0x200000)
    cpu.mem_write(TASK + 0x108B3A, b"\x01")
    draws = []
    arguments = {0x4077C0: 1, 0x407870: 2, 0x4079C0: 2, 0x56CE80: 0}

    def capture(machine, address, _size, _context):
        sp = machine.reg_read(UC_X86_REG_ESP)
        count = arguments[address] + 1
        ret, *args = struct.unpack(f"<{count}I", machine.mem_read(sp, 4 * count))
        if address == 0x4079C0:
            rect = struct.unpack("<4h", machine.mem_read(TASK + 0xDE7A8, 8))
            draws.append((args[0], args[1], rect))
        machine.reg_write(UC_X86_REG_ESP, sp + 4 * count)
        machine.reg_write(UC_X86_REG_EIP, ret)

    for address in arguments:
        cpu.hook_add(UC_HOOK_CODE, capture, begin=address, end=address)

    def render(budget, elapsed):
        draws.clear()
        cpu.mem_write(TASK + 0x2E6F4, struct.pack("<3I", max(0, budget-elapsed), elapsed, budget))
        cpu.mem_write(STACK, struct.pack("<I", STOP))
        cpu.reg_write(UC_X86_REG_ECX, TASK)
        cpu.reg_write(UC_X86_REG_ESP, STACK)
        cpu.emu_start(0x467C20, STOP, count=100000)
        if cpu.reg_read(UC_X86_REG_EIP) != STOP or len(draws) != 25:
            raise RuntimeError("incomplete native clock draw")
        return draws

    return render


def verify(path):
    render = original_renderer()
    with ZipFile(path) as archive:
        def image(name):
            return Image.open(io.BytesIO(archive.read(name))).convert("RGBA")

        sheet = image("digits.png")
        background = image("background.png")
        for scene, budget in ((1, 0x7FFFFFFF), (2, 72000)):
            for tick in (0, 1, 59, 60, 61, 3404):
                expected = background.copy()
                for x, y, rect in render(budget, tick):
                    expected.alpha_composite(sheet.crop(rect), (x-320, y-4))
                actual = image(f"clock-{scene}-{tick}.png")
                diff = np.abs(np.asarray(expected, dtype=np.int16)[:, :, :3] - np.asarray(actual)[:, :, :3])
                for left, right in ((8, 135), (240, 297)):
                    region = diff[2:16, left:right]
                    if region.max() > 1:
                        raise ValueError(f"MAP{scene} tick {tick}, x={left+320}, max channel delta {region.max()}")
            print(f"MAP{scene}: 6 rendered clock samples matched 150 original submissions")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture", type=Path, help="ZIP of the PNG files from verify_sortie_clock.gd")
    verify(parser.parse_args().capture)
