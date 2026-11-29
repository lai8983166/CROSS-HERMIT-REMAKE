"""Check the original MAP44 allied guard notification against the captured opening."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import struct
import zlib

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP


def changed_slots(image, source, disable_sharing):
    machine = Uc(UC_ARCH_X86, UC_MODE_32)
    pages = set()
    regions = [(0x400000, image)]
    regions.extend((int(address), zlib.decompress(base64.b64decode(payload)))
                   for address, payload in source["regions"].items())
    for address, data in regions:
        for page in range(address & ~4095, (address + len(data) + 4095) & ~4095, 4096):
            if page not in pages:
                machine.mem_map(page, 4096)
                pages.add(page)
        machine.mem_write(address, data)

    controller = source["controller"]
    work = controller + 0x80AEC
    sender = work + 246 * 0x520
    target = work + 191 * 0x520
    if disable_sharing:
        machine.mem_write(sender + 0x2AC + 0x17, bytes(1))
    stack, end = 0x70008000, 0x7000FFF0
    machine.mem_map(0x70000000, 65536)
    machine.mem_write(stack, struct.pack("<III", end, sender, target))
    machine.reg_write(UC_X86_REG_ESP, stack)
    machine.reg_write(UC_X86_REG_ECX, controller)
    before = machine.mem_read(work, 250 * 0x520)
    machine.emu_start(0x47B2C0, end, count=150000)
    if machine.reg_read(UC_X86_REG_EIP) != end or machine.reg_read(UC_X86_REG_ESP) != stack + 12:
        raise ValueError("Original notification did not return with its arguments consumed")
    after = machine.mem_read(work, len(before))
    changes = []
    for slot in range(250):
        offset = slot * 0x520 + 0x4FC
        old, = struct.unpack_from("<h", before, offset)
        new, = struct.unpack_from("<h", after, offset)
        if old != new:
            changes.append([slot, old, new])
    return changes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("opening", type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    report = json.loads((root / "analysis/m3-adventure44-guard495-original-share.json").read_bytes())
    image = (root / "analysis/hermit_game.exe").read_bytes()
    raw = args.opening.read_bytes()
    if (hashlib.sha256(image).hexdigest() != report["image_sha256"]
            or hashlib.sha256(raw).hexdigest() != report["capture_sha256"]):
        raise ValueError("Original image or opening capture differs")
    source = json.loads(raw)["sight_inputs"]
    if changed_slots(image, source, False) != [[245, -1, 191]] or changed_slots(image, source, True):
        raise ValueError("Original target sharing or disabled control differs")
    print("Guard 245 received slot 191. Disabling sender AI +17h left every shared target unchanged.")


if __name__ == "__main__":
    main()
