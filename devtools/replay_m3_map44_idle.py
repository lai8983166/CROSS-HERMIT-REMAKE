"""Run original 476250 and 467E00 on the captured MAP44 opening units."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import struct
import zlib

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP


def replay(sample, clocks, roam_entry=False):
    source = sample["sight_inputs"]
    if sample["scene"] != 44 or sample["date"] != [13, 2]:
        raise ValueError("unexpected opening")
    image = (Path(__file__).resolve().parents[1] / "analysis/hermit_game.exe").read_bytes()
    if hashlib.sha256(image).hexdigest() != "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005":
        raise ValueError("unexpected source image")
    ctrl = source["controller"]
    machine = Uc(UC_ARCH_X86, UC_MODE_32)
    machine.mem_map(0x400000, (len(image)+4095)//4096*4096)
    machine.mem_write(0x400000, image)
    start = ctrl & ~4095
    machine.mem_map(start, (ctrl-start+0x118000+4095)//4096*4096)
    work = ctrl+0x80aec
    records = ctrl+0xd0c2c
    for address in (work, records):
        machine.mem_write(address, zlib.decompress(base64.b64decode(source["regions"][str(address)])))
    slots = [unit["slot"] for unit in sample["units"] if unit["state"] == 1 and unit["action"] == 2]
    pending = sorted(slots)
    stack, end = 0x70008000, 0x70010000
    machine.mem_map(stack-32768, 65536)
    machine.mem_write(ctrl+0x2e70c, struct.pack("<II", 0x87654321, 0))
    def invoke(address, stop, unit):
        machine.mem_write(stack, struct.pack("<II", end, unit))
        machine.reg_write(UC_X86_REG_ESP, stack)
        machine.reg_write(UC_X86_REG_ECX, ctrl)
        machine.emu_start(address, stop, count=2000)
        if machine.reg_read(UC_X86_REG_EIP) != stop:
            raise ValueError(f"callback {address:#x} did not reach {stop:#x}")

    rows = []
    for clock in range(1, clocks+1):
        changes = []
        roam_inputs = []
        for slot in pending.copy():
            unit = work+slot*0x520
            current, _, request, _ = machine.mem_read(unit+0x290, 4)
            if request:
                machine.mem_write(unit+0x290, bytes((request, current, 0, 0)))
                current = request
            if current == 2:
                invoke(0x476250, end, unit)
            elif current == 15:
                invoke(0x476470, end, unit)
            elif current == 23:
                # Stop at path selection after the original direction draw.
                invoke(0x4771d0, 0x438ba0, unit)
                sp = machine.reg_read(UC_X86_REG_ESP)
                x, y, direction, _, movement, occupied = struct.unpack("<6I", machine.mem_read(sp+4,24))
                dx, dy = struct.unpack_from("<hh",image,0x1ff95c+direction*4)
                roam_inputs.append(dict(slot=slot,cell=[x&65535,y&65535],direction=direction,
                                        step=[dx,dy],movement=movement,occupancy_argument=occupied))
                pending.remove(slot)
                continue
            else:
                pending.remove(slot)
                continue
            timer, = struct.unpack("<h", machine.mem_read(unit+10, 2))
            machine.mem_write(unit+10, struct.pack("<h", timer+1))
            request = machine.mem_read(unit+0x292, 1)[0]
            if request:
                changes.append([slot, request])
                if not roam_entry:
                    pending.remove(slot)
        state, count = struct.unpack("<II", machine.mem_read(ctrl+0x2e70c, 8))
        rows.append({"clock": clock, "rng_state": state, "draws": count, "requests": changes})
        if roam_inputs:
            rows[-1]["roam_inputs"] = roam_inputs
    return rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture", type=Path)
    parser.add_argument("clocks", type=int, choices=range(1, 181), metavar="CLOCKS")
    parser.add_argument("--roam-entry", action="store_true")
    args = parser.parse_args()
    print(json.dumps(replay(json.loads(args.capture.read_bytes()), args.clocks, args.roam_entry)))
