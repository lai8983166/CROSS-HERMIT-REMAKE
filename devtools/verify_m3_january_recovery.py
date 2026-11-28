"""Check Iron Wall, Vitality, Hermit Ward and Spring using the original routines."""
import argparse
import hashlib
import json
from pathlib import Path
import struct

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_EIP, UC_X86_REG_ESP
from tools.school_personal_skills_export import original_equipment
from tools.tactics_exit_emulation import BASE, SOURCE, SOURCE_SHA256


def verify():
    image = SOURCE.read_bytes()
    assert hashlib.sha256(image).hexdigest() == SOURCE_SHA256
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(BASE, (len(image) + 4095) & ~4095)
    cpu.mem_write(BASE, image)
    end, actor, record, output, stack = 0x10000, 0x11000, 0x13000, 0x14000, 0x18000
    cpu.mem_map(end, 0x9000)
    cpu.mem_write(actor + 0x258, struct.pack('<I', record))

    def original(address, *args):
        cpu.mem_write(stack, struct.pack('<' + 'I' * (1+len(args)), end, *args))
        cpu.reg_write(UC_X86_REG_ESP, stack)
        cpu.emu_start(address, end, count=6000)
        assert cpu.reg_read(UC_X86_REG_EIP) == end
        return cpu.reg_read(UC_X86_REG_EAX) & 0xffff

    assert struct.unpack_from('<I', image, 0x738998-BASE+4*33)[0] == 0x4dc390
    for vital in (0, 19, 20, 99, 100, 135, 255):
        cpu.mem_write(record+0x24, bytes([vital]))
        cpu.mem_write(output, bytes([255])*0x24)
        original(0x4dc390, record, output)
        expected = bytearray(0x24)
        struct.pack_into('<2h', expected, 12, 2+vital*5//100, 10+vital*5//100)
        assert bytes(cpu.mem_read(output, 0x24)) == expected
    for skill, callback in [(3,0x4db500),(5,0x4db690)]:
        assert struct.unpack_from('<I',image,0x738998-BASE+4*skill)[0] == callback
        for strength in (0,9,10,19,99,100,135,255):
            cpu.mem_write(record+12,bytes([strength]))
            cpu.mem_write(output,bytes([255])*0x24)
            original(callback,record,output)
            expected=bytearray(0x24)
            if skill==3:
                struct.pack_into('<2h',expected,8,strength*20//100,strength*10//100)
                struct.pack_into('<h',expected,14,-(strength*10//100))
            else:
                struct.pack_into('<h',expected,16,20+strength)
            assert bytes(cpu.mem_read(output,0x24)) == expected
    row = 0x6c2dc8+48*72
    selectors = 0x6d4e58+48*7
    assert bytes(cpu.mem_read(selectors, 7)) == bytes([4,255,6,0,8,8,4])
    assert struct.unpack('<4H', cpu.mem_read(row+8, 8)) == (300,60,0,480)
    assert bytes(cpu.mem_read(row+18, 2)) == bytes([0,0])
    assert bytes(cpu.mem_read(row+22, 2)) == bytes([4,5])
    for intellect in (1, 39, 61, 100, 135):
        cpu.mem_write(record+4, bytes([11,24,35,46,intellect,68,79]))
        assert original(0x48a380, selectors, row, actor, output) == 80+intellect*50//100
        assert original(0x48a730, selectors, row, actor, output) == 50+intellect*25//100
        assert original(0x4ddf40, actor, 48) == 0
    for perception in (0,19,47,99,100,135):
        cpu.mem_write(record+4,bytes([17,31,perception,61,73,89,99]))
        for skill,base,percent in [(31,8,5),(57,10,10),(59,18,10)]:
            assert original(0x4ddc60,actor,skill)&0xff == min(32,base+perception*percent//100)
    print("Original passive modifier blocks and Spring power, spread and self-target range passed.")


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--school", nargs=2, type=Path, metavar=("BEFORE","AFTER"))
    parser.add_argument("--warriors",type=Path,metavar="PREPARED_DIRECTORY")
    args = parser.parse_args()
    verify()
    if args.school:
        before, after = (json.loads(path.read_bytes()) for path in args.school)
        for member, skill in [(7,48), (16,33), (21,33)]:
            student = next(row for row in before["participants"] if row["character_id"]==member)
            actual = next(row for row in after["participants"] if row["character_id"]==member)
            result = original_equipment(member, student["job"], skill, 0, student["equipped_skills"], student["skill_statuses"])
            assert result == (actual["equipped_skills"], actual["skill_statuses"])
        print("Original school equipment and all 84 availability flags matched for three students.")

    if args.warriors:
        from devtools.verify_m3_january_gear import verify as original_battle
        before=json.loads((args.warriors/"before.json").read_bytes())
        after=json.loads((args.warriors/"warrior-equipment.json").read_bytes())
        for member, skill in [(16,3),(17,3),(20,5),(10,5),(21,3)]:
            a=next(row for row in before["participants"] if row["character_id"]==member)
            b=next(row for row in after["participants"] if row["character_id"]==member)
            assert original_equipment(member,a["job"],skill,0,a["equipped_skills"],a["skill_statuses"]) == (b["equipped_skills"],b["skill_statuses"])
        projected=json.loads((args.warriors/"warrior-stats.json").read_bytes())
        original_battle(after,after,[],projected)
