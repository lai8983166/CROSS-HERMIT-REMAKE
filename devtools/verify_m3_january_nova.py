"""Check the January Nova equipment and combat selectors against original x86."""
import argparse
import json
import struct
from pathlib import Path

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_EIP, UC_X86_REG_ESP

from tools.school_personal_skills_export import original_equipment
from tools.tactics_exit_emulation import SOURCE, SOURCE_SHA256
import hashlib


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("before_bundle", type=Path)
    cli.add_argument("prepared_bundle", type=Path)
    cli.add_argument("--strike", type=Path, help="School bundle after equipping the six warriors")
    args = cli.parse_args()

    def actor(path, member):
        bundle = json.loads(path.read_bytes())
        return next(p for p in bundle["participants"] if p["character_id"] == member)

    before, after = actor(args.before_bundle,28), actor(args.prepared_bundle,28)
    slots, statuses = original_equipment(28, before["job"], 75, 0,
                                         before["equipped_skills"], before["skill_statuses"])
    assert (slots, statuses) == (after["equipped_skills"], after["skill_statuses"])
    image = SOURCE.read_bytes()
    assert hashlib.sha256(image).hexdigest() == SOURCE_SHA256
    row = 0x6C2DC8 + 75 * 72
    selectors = 0x6D4E58 + 75 * 7
    assert image[selectors - 0x400000:selectors - 0x400000 + 7] == bytes([4, 255, 6, 0, 12, 12, 1])
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(0x400000, (len(image) + 4095) // 4096 * 4096)
    cpu.mem_write(0x400000, image)
    cpu.mem_map(0x10000, 0x9000)
    actor_ptr, record, packet, stack, end = 0x11000, 0x13000, 0x14000, 0x18000, 0x10000
    cpu.mem_write(actor_ptr + 0x258, struct.pack("<I", record))
    cpu.mem_write(record + 4, bytes(after["attributes"]))

    def original(entry, arguments):
        cpu.mem_write(stack, struct.pack("<"+"I"*(1+len(arguments)), end, *arguments))
        cpu.reg_write(UC_X86_REG_ESP, stack)
        cpu.emu_start(entry, end, count=2000)
        assert cpu.reg_read(UC_X86_REG_EIP) == end
        return cpu.reg_read(UC_X86_REG_EAX) & 0xFFFF

    power = original(0x48A380, [selectors, row, actor_ptr, packet])
    spread = original(0x48A730, [selectors, row, actor_ptr, packet])
    reach = original(0x4DDF40, [actor_ptr, 75])
    strength, _, sense, _, intellect, _, _ = after["attributes"]
    assert (power, spread, reach) == ((intellect + strength + 500)*intellect//100*75//100,
                                    (intellect + strength + 50)*intellect//100*50//100,
                                    3+sense*5//100)
    earth_before, earth_after = actor(args.before_bundle,30), actor(args.prepared_bundle,30)
    ward_slots, ward_statuses = original_equipment(30, earth_before["job"], 55, 0,
                                                   earth_before["equipped_skills"], earth_before["skill_statuses"])
    assert (ward_slots,ward_statuses) == (earth_after["equipped_skills"],earth_after["skill_statuses"])
    effect = 0x15000
    cpu.mem_write(effect+4,struct.pack("<H",55))
    for intelligence, defense, resistance in [(25,12,15),(88,240,93)]:
        cpu.mem_write(record+8,bytes([intelligence]))
        cpu.mem_write(packet+10,bytes([resistance,defense]))
        original(0x4DF880,[effect,actor_ptr,packet])
        gain=10+intelligence*10//100
        assert list(cpu.mem_read(packet+10,2)) == [min(100,resistance+gain),min(255,defense+gain)]
    # The conditions for spells 57 and 55 have equal original priority.
    # Both deliveries use kind 2, so the later packet replaces the earlier one.
    for current, incoming in [(50,51),(51,50)]:
        cpu.mem_write(effect, bytes([current]))
        assert original(0x48FE50,[actor_ptr,effect,packet,incoming]) == 1
    if args.strike:
        strike_row = 0x6C2DC8+2*72
        strike_selectors = 0x6D4E58+2*7
        for member in (6,16,17,20,21,10):
            base=actor(args.prepared_bundle,member)
            equipped=actor(args.strike,member)
            slot=1 if member==21 else 0
            assert original_equipment(member,base['job'],2,slot,base['equipped_skills'],base['skill_statuses']) == (equipped['equipped_skills'],equipped['skill_statuses'])
            strength=equipped['attributes'][0]
            cpu.mem_write(record+4,bytes(equipped['attributes']))
            cpu.mem_write(record+0x37,bytes([4]))
            cpu.mem_write(packet,struct.pack('<3H',116,37,95))
            assert original(0x48A380,[strike_selectors,strike_row,actor_ptr,packet])==116+20+strength*50//100
            assert original(0x48A730,[strike_selectors,strike_row,actor_ptr,packet])==37+10+strength*10//100
            assert original(0x4DDF40,[actor_ptr,2])==4
            basic,=struct.unpack_from('<H',image,0x2B2D88+equipped['job']*64+24)
            assert image[0x2C2DC8+basic*72+22]+image[strike_row-0x400000+22]==3
        print('Original skill 2 school writes, 84 statuses, reach, affected radius and attack packets verified for six warriors')
    print("Original 75 and 55 equipment and 84 statuses, Nova power/spread/reach:",
          power,spread,reach,"Earth Harmony snapshot and caps verified")


if __name__ == "__main__":
    main()
