"""Compare April students' basic recovery catalog poses to original per-clock draw calls."""
import json
import struct
import sys
from pathlib import Path

from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EIP, UC_X86_REG_ESP

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import dxanim_lib as dx
from export_sortie_light import AttachedEffectClock, EXE, EXE_SHA256, checked_bytes

# The catalog uses screen-up for keypad 2, while the actor uses keypad 8.
SLOTS = {8: "S", 9: "SE", 6: "E", 3: "NE", 2: "N", 1: "NW", 4: "W", 7: "SW"}


def verify_skin(image, skin):
    source = skin["source"]
    data = checked_bytes(ROOT / source["local_file"], source["sha256"])
    machine = AttachedEffectClock(image, data, dx.parse_dxanim(data))
    cpu = machine.cpu
    job = skin["job"]
    group = struct.unpack_from("<h", image, 0x210538 + job * 8 + 4)[0] + 8
    for offset, table in ((0x4C, 0x20E850), (0x50, 0x20F070)):
        cpu.mem_write(machine.ASSET + offset, image[table + 4*group:table + 4*group + 4])
    attack = struct.unpack_from("<H", image, 0x2B2D88 + job * 64 + 24)[0]
    action = image[0x211538 + attack * 16 + 2]
    frame = None
    draws = []

    def capture(mu, address, _size, _context):
        nonlocal frame
        stack = mu.reg_read(UC_X86_REG_ESP)
        ret, a, b = struct.unpack("<Iii", mu.mem_read(stack, 12))
        if address == 0x407870:
            frame = b
        else:
            draws.append((frame, a, b))
        mu.reg_write(UC_X86_REG_ESP, stack + 12)
        mu.reg_write(UC_X86_REG_EIP, ret)

    for address in (0x407870, 0x4079C0):
        cpu.hook_add(UC_HOOK_CODE, capture, begin=address, end=address)
    for direction, slot in SLOTS.items():
        pose = skin["actions"]["basic_recover"][slot]
        assert pose["loop_from"] is None
        expected = []
        for step in pose["steps"]:
            layer, = step["layers"]
            rect = skin["frames"][str(layer["frame"])]["canvas"]
            x = rect["x"] - rect["w"]//2 + layer["x"]
            y = rect["y"] - rect["h"]//2 + layer["y"]
            if bool(pose["flags"] & 1) != layer["flip_x"]:
                x = -x
            if bool(pose["flags"] & 2) != layer["flip_y"]:
                y = -y
            expected.extend([(layer["frame"], x, y)] * step["duration_ticks"])
        machine.call(0x409EF0, machine.OWNER)
        cpu.mem_write(machine.OWNER + 0x1C, struct.pack("<I", machine.ASSET))
        machine.call(0x465040, machine.OWNER, action, direction)
        for age in range(100):
            # In 46B760, 475700 changes the action before 40A100 updates the body.
            machine.call(0x40A100, machine.OWNER)
            machine.call(0x40A1E0)
            machine.call(0x40A220, machine.OWNER)
            draws.clear()
            machine.call(0x40A290, machine.ASSET + 0x3000, 0, 0, 2, 3, 1)
            desired = expected[min(age + 1, len(expected) - 1)]
            assert draws == [desired], (source["local_file"], direction, age, draws, desired)
    return len(SLOTS) * 100


def main():
    image = checked_bytes(EXE, EXE_SHA256)
    checked = {}
    for folder in ("school_one", "school_two"):
        catalog = json.loads((ROOT / "prototype/assets" / folder / "catalog.json").read_bytes())
        assert catalog["source_image_sha256"] == EXE_SHA256
        for skin in catalog["skins"].values():
            poses = skin["actions"].get("basic_recover")
            if poses is None:
                continue
            key = skin["source"]["sha256"], skin["job"]
            if key in checked:
                assert poses == checked[key]
                continue
            verify_skin(image, skin)
            checked[key] = poses
    print(f"{len(checked)} archive/job pairs, eight directions, "
          f"{len(checked)*len(SLOTS)*100} original frame and coordinate submissions")


if __name__ == "__main__":
    main()
