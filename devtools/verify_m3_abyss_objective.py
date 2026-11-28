"""Run the 48-67 and 68 objective handlers at their original predicate boundaries."""
import argparse
import hashlib
import json
import struct
from itertools import product
from pathlib import Path

from unicorn import Uc, UC_ARCH_X86, UC_HOOK_CODE, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_ECX, UC_X86_REG_ESP
from tools.tactics_exit_emulation import BASE, SOURCE, SOURCE_SHA256


def run(image, final, clock, mode, defeated, in_exit, clean, lost):
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(BASE, (len(image)+4095)&~4095)
    cpu.mem_write(BASE,image)
    work, stack, end = 0x2000000, 0x2300000, 0x2400000
    cpu.mem_map(work,0x120000)
    cpu.mem_map(stack,0x10000)
    cpu.mem_map(end,4096)
    top = stack+0xf000
    cpu.reg_write(UC_X86_REG_ESP,top)
    cpu.reg_write(UC_X86_REG_ECX,work)
    cpu.mem_write(top, struct.pack('<I',end))
    cpu.mem_write(work+0x2e6f8,struct.pack('<i',clock))
    def stub(address, value, pop):
        cpu.mem_write(address,b'\xb8'+struct.pack('<I',int(value))+b'\xc2'+struct.pack('<H',pop))
    stub(0x4e2720, in_exit if final else mode, 0)
    stub(0x431d40, 1, 4)
    stub(0x469220, False, 4)
    statuses=iter(defeated if isinstance(defeated,tuple) else (defeated,)*3)
    def status(machine,_address,_size,_user):
        machine.reg_write(UC_X86_REG_EAX,int(next(statuses)))
    cpu.hook_add(UC_HOOK_CODE,status,begin=0x469225,end=0x469225)
    stub(0x430c90, in_exit, 8)
    stub(0x430c30, clean, 0)
    stub(0x430f60, lost, 0)
    stub(0x454ab0, 0, 4)
    stub(0x56ce80, 0, 0)
    choice = []
    def capture(machine,_address,_size,_user):
        choice.append(struct.unpack('<I',machine.mem_read(machine.reg_read(UC_X86_REG_ESP)+4,4))[0])
    cpu.hook_add(UC_HOOK_CODE,capture,begin=0x454ab0,end=0x454ab0)
    cpu.emu_start(0x436460 if final else 0x4362e0,end,count=2000)
    return choice


def verify_placement_radius(image):
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(BASE, (len(image)+4095)&~4095)
    cpu.mem_write(BASE, image)
    stack = 0x2000000
    cpu.mem_map(stack, 4096)
    top = stack+2048
    cpu.mem_write(0x7A49F8, struct.pack('<I',1))
    cpu.mem_write(0x7A49F4, struct.pack('<I',stack))
    cpu.reg_write(UC_X86_REG_ESP, top)
    cpu.mem_write(top, struct.pack('<4I',0,1249,41,66))
    cpu.emu_start(0x4987C0,0x47FCF0,count=100)
    args = cpu.mem_read(cpu.reg_read(UC_X86_REG_ESP)+4,16)
    assert struct.unpack('<4I',args)==(1249,41,66,10)


def verify_route(image, path):
    from tools.school_january_abyss import catalog

    floors = catalog()['floors']
    rows = json.loads(path.read_text(encoding='utf-8'))['floors']
    assert [row['scene'] for row in rows] == list(range(48, 69))
    for row in rows:
        final = row['scene'] == 68
        defeated = tuple(row['targets_defeated'])
        if final:
            assert not defeated and row['escaped_id'] in row['survivor_ids']
            mode = 0
        else:
            objective = floors[str(row['scene'])]
            assert len(defeated) == objective['target_count'] and all(defeated)
            mode = 2 if len(defeated) == 3 else int(len(objective['target_cells']) == 3)
        assert row['in_exit'] and row['survivors'] > 0
        selected = run(image, final, row['elapsed'], mode, defeated, row['in_exit'],
                       row['casualties'] == 0, row['survivors'] == 0)
        assert selected == [row['script_sub']], (row['scene'], selected, row['script_sub'])
    print(f'{len(rows)} replayed floor results matched original objective handlers.')


if __name__=='__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--floors', type=Path, help='JSON from verify_m3_abyss_clear.gd')
    args = parser.parse_args()
    image=SOURCE.read_bytes()
    assert hashlib.sha256(image).hexdigest()==SOURCE_SHA256
    verify_placement_radius(image)
    count=0
    for mode in [0,1,2]:
        for c,expected in [(18000,2),(18001,8),(54000,8),(54001,11)]:
            for clean in (False,True):
                result=expected if clean or expected!=2 else 5
                assert run(image,False,c,mode,True,True,clean,True)==[result]
                count+=1
        for defeated,in_exit in [(False,True),(True,False),(False,False)]:
            for lost in [True,False]:
                assert run(image,False,0,mode,defeated,in_exit,True,lost)==([14] if lost else [])
                count+=1
    for states in product((False,True),repeat=3):
        assert run(image,False,1,2,states,True,True,False)==([2] if all(states) else [])
        count+=1
    for in_exit in [True,False]:
        for clean in [True,False]:
            for lost in [True,False]:
                assert run(image,True,0,0,False,in_exit,clean,lost)==([2 if clean else 5] if in_exit else [14] if lost else [])
                count+=1
    print(f'{count} original dungeon objective selector cases passed.')
    if args.floors:
        verify_route(image, args.floors)
