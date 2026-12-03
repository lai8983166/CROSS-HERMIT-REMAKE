"""Execute job 383's original release and check the 483 effect and variant tables."""
import json
import struct

from unicorn.x86_const import UC_X86_REG_EAX

from verify_sortie_recovery_poses import (
    ROOT, EXE, EXE_SHA256, SLOTS, AttachedEffectClock, checked_bytes, dx,
)


def original():
    image = checked_bytes(EXE, EXE_SHA256)
    skin = json.loads((ROOT / "prototype/assets/school_two/catalog.json").read_bytes())["skins"]["job383_v1"]
    raw = checked_bytes(ROOT / skin["source"]["local_file"], skin["source"]["sha256"])
    machine = AttachedEffectClock(image, raw, dx.parse_dxanim(raw))
    group = struct.unpack_from("<h", image, 0x210538 + skin["job"]*8 + 4)[0] + 8
    for offset, table in ((0x4C, 0x20E850), (0x50, 0x20F070)):
        machine.cpu.mem_write(machine.ASSET+offset, image[table+4*group:table+4*group+4])
    return image, machine


def select(machine, action, direction):
    cpu = machine.cpu
    cpu.mem_write(machine.POOL, bytes(88*2048))
    machine.call(0x409EF0, machine.OWNER)
    cpu.mem_write(machine.OWNER+0x1C, struct.pack("<I", machine.ASSET))
    machine.call(0x465040, machine.OWNER, action, direction)


def step(machine):
    machine.call(0x40A100, machine.OWNER)
    machine.call(0x40A1E0)
    machine.call(0x40A220, machine.OWNER)


def check_damage(machine):
    # marchLater at 1790, before 482A30 writes the archer's pending packet.
    cpu = machine.cpu
    cpu.mem_map(machine.ASSET+0x20000, 0x10000)
    rng = machine.ASSET+0x2E70C
    cpu.mem_write(rng, struct.pack("<II", 2083588308, 1907))
    attacker, defender = machine.ASSET+0x10000, machine.ASSET+0x10100
    cpu.mem_write(attacker, struct.pack("<HH", 8, 6))
    cpu.mem_write(defender+10, bytes([3, 2]))
    cpu.mem_write(defender+24, struct.pack("<iiiH", 100, 0, 0, 7))
    machine.call(0x4826F0, attacker, defender)
    assert cpu.reg_read(UC_X86_REG_EAX) == 2
    assert struct.unpack("<i", cpu.mem_read(attacker+40, 4)) == (10,)
    assert struct.unpack("<II", cpu.mem_read(rng, 8)) == (138311253, 1908)


def main():
    image, machine = original()
    assert struct.unpack_from("<4B6h", image, 0x211538+483*16) == (12, 7, 15, 0, 0, 0, 483, 0, 0, 0)
    assert struct.unpack_from("<3h", image, 0x213B78+483*6) == (2052, 2013, 2013)
    # 482E2A dispatches effect 2013 past the optional variant draw.
    index = image[0x82EA8+2013-2001]
    assert struct.unpack_from("<I", image, 0x82EA0+index*4)[0] == 0x482E5F
    for direction in sorted(SLOTS):
        select(machine, 7, direction)
        hits = []
        for age in range(128):
            step(machine)
            if machine.cpu.mem_read(machine.OWNER+9, 1)[0]:
                hits.append(age)
                machine.cpu.mem_write(machine.OWNER+9, bytes(1))
            if not any(machine.cpu.mem_read(machine.OWNER+4, 4)) and not machine.nodes():
                break
        assert hits == [11] and age == 41, (direction, hits, age)
    check_damage(machine)
    print("Job 383, eight directions, signal 11, end 41, fixed effect 2013, original packet 10/2")


if __name__ == "__main__":
    main()
