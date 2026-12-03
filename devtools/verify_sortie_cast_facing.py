"""Observe original field-target coordinates, keypad facing and selected caster programs."""
import hashlib
import json
import struct
import sys
from pathlib import Path

from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EIP, UC_X86_REG_ESP, UC_X86_REG_FPCW

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import dxanim_lib as dx
from export_sortie_light import AttachedEffectClock, EXE, EXE_SHA256, checked_bytes
from verify_sortie_recovery_poses import SLOTS


def check_caster(image, skin, skills):
    data = checked_bytes(ROOT / skin["source"]["local_file"], skin["source"]["sha256"])
    machine = AttachedEffectClock(image, data, dx.parse_dxanim(data))
    cpu = machine.cpu
    cpu.reg_write(UC_X86_REG_FPCW, 0x27F)
    unit, record = machine.ASSET + 0x4000, machine.ASSET + 0x5000
    cpu.mem_write(unit + 0x258, struct.pack("<I", record))
    cpu.mem_write(record + 2, struct.pack("<H", skin["character_id"]))
    cpu.mem_write(unit + 0x44, struct.pack("<I", machine.ASSET))
    group = struct.unpack_from("<h", image, 0x210538 + skin["job"]*8 + 4)[0] + 8
    for dst, table in ((0x4C, 0x20E850), (0x50, 0x20F070)):
        cpu.mem_write(machine.ASSET + dst, image[table + 4*group:table + 4*group + 4])
    # MAP01 role 3's opening foot. Retain fractions to verify signed shifts to pixels.
    ox, oy = 1040, 248
    cpu.mem_write(unit + 0x2EC, struct.pack("<ii", (ox << 16) + 32768, (oy << 16) + 65535))
    seen = bytearray()
    for dy in range(-32, 33):
        for dx_ in range(-32, 33):
            machine.call(0x46C120, unit, ox + dx_, oy + dy)
            seen.extend(cpu.mem_read(unit + 0x28A, 1))
    digest = hashlib.sha256(seen).hexdigest()
    selected = []
    draws = []
    frame = None

    def observe(mu, address, _size, _context):
        nonlocal frame
        stack = mu.reg_read(UC_X86_REG_ESP)
        if address == 0x409FF0:
            owner, block, index, flip = struct.unpack("<4I", mu.mem_read(stack + 4, 16))
            assert owner == unit + 0x48
            selected.append((block, index, flip))
            return
        ret, a, b = struct.unpack("<Iii", mu.mem_read(stack, 12))
        if address == 0x407870:
            frame = b
        else:
            draws.append((frame, a, b))
        mu.reg_write(UC_X86_REG_ESP, stack + 12)
        mu.reg_write(UC_X86_REG_EIP, ret)

    for address in (0x409FF0, 0x407870, 0x4079C0):
        cpu.hook_add(UC_HOOK_CODE, observe, begin=address, end=address)
    machine.call(0x409EF0, unit + 0x48)
    cpu.mem_write(unit + 0x48 + 0x1C, struct.pack("<I", machine.ASSET))
    cases = [(4,0,6), (-4,0,4), (0,0,6), (0,4,2), (0,-4,8), (2,2,3),
             (2,-2,9), (-2,-3,7), (-2,-2,4), (-2,2,1), (3,1,6)]
    for skill in skills:
        target_type = image[0x2C2DC8 + skill * 72 + 24]
        assert target_type == 4
        actions = image[0x211538 + skill * 16:0x211538 + skill * 16 + 3]
        for x, y, keypad in cases:
            cpu.mem_write(unit + 0x4F0, bytes((32 + x, 15 + y)))
            machine.call(0x47BC90, unit, target_type)
            target = struct.unpack("<hh", cpu.mem_read(unit + 0x4D0, 4))
            assert target == (ox + 32*x, oy + 16*y)
            machine.call(0x46C120, unit, *target)
            actual = cpu.mem_read(unit + 0x28A, 1)[0]
            assert actual == keypad, (skill, x, y, keypad, actual)
            for phase, action in zip(("cast", "attack", "recover"), actions):
                name = f"{31 if skill == 29 else skill}_{phase}"
                pose = skin["actions"][name][SLOTS[keypad]]
                machine.call(0x46BCC0, unit, action)
                assert selected.pop() == (pose["block"], pose["animation"], pose["flags"])
                if phase != "cast":
                    continue
                machine.call(0x40A100, unit + 0x48)
                machine.call(0x40A1E0)
                machine.call(0x40A220, unit + 0x48)
                draws.clear()
                machine.call(0x40A290, machine.ASSET + 0x3000, 0, 0, 2, 3, 1)
                layer, = pose["steps"][0]["layers"]
                rect = skin["frames"][str(layer["frame"])]["canvas"]
                left = rect["x"] - rect["w"]//2 + layer["x"]
                top = rect["y"] - rect["h"]//2 + layer["y"]
                if bool(pose["flags"] & 1) != layer["flip_x"]:
                    left = -left
                assert draws == [(layer["frame"], left, top)], (skill, keypad, draws)
    return digest, len(cases) * len(skills) * 3


def main():
    image = checked_bytes(EXE, EXE_SHA256)
    catalog = json.loads((ROOT / "prototype/assets/school_one/catalog.json").read_bytes())
    results = []
    for role, skills in ((3, (57, 59)), (9, (29, 31))):
        key = catalog["scenes"]["1"]["player_skins"][str(role)]
        results.append(check_caster(image, catalog["skins"][key], skills))
    assert results[0][0] == results[1][0] == "ed492c663a793007b24a12fb25477d68bf6c7137bafc219bea949f073dc030de"
    print("4225 signed-pixel offsets per caster, SHA-256", results[0][0])
    print(sum(count for _, count in results), "ground-target preparation, release and recovery program selections")
    print("44 aimed preparation draw submissions matched their original bitmap and pixel position")


if __name__ == "__main__":
    main()
