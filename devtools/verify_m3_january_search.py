"""Execute the original January search clocks and retarget probability comparisons."""
import hashlib
import json
import struct

from unicorn import Uc, UC_ARCH_X86, UC_HOOK_CODE, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_EIP, UC_X86_REG_ESP

from tools.school_sortie_export import record_rules
from tools.tactics_exit_emulation import ROOT, SOURCE, SOURCE_SHA256


def main():
    image = SOURCE.read_bytes()
    assert hashlib.sha256(image).hexdigest() == SOURCE_SHA256
    captured = json.loads((ROOT/'prototype/data/school_january_search.json').read_bytes())
    abyss = json.loads((ROOT/'prototype/data/school_january_abyss_search.json').read_bytes())
    assert list(map(int,abyss)) == list(range(48,69))
    captured.update(abyss)
    settings = set()
    for scene, rows in captured.items():
        templates = record_rules(int(scene),image)['templates']
        original = []
        for raw in templates:
            template = bytes.fromhex(raw)
            original.append([struct.unpack_from('<i',template,32)[0],template[39],template[47]])
        assert rows == original
        settings.update(map(tuple,rows))
    cpu = Uc(UC_ARCH_X86,UC_MODE_32)
    cpu.mem_map(0x400000,(len(image)+4095)//4096*4096)
    cpu.mem_write(0x400000,image)
    cpu.mem_map(0x10000,0x10000)
    actor, target, stack, end = 0x12000,0x14000,0x18000,0x10000
    scans=[]
    rolls=[]

    def leaf(emulator, address, _size, _data):
        sp = emulator.reg_read(UC_X86_REG_ESP)
        resume, = struct.unpack('<I',emulator.mem_read(sp,4))
        if address==0x467E00:
            answer=rolls.pop()
            args=8
        else:
            scans.append(address)
            answer=0
            args=4
        emulator.reg_write(UC_X86_REG_EAX,answer)
        emulator.reg_write(UC_X86_REG_ESP,sp+4+args)
        emulator.reg_write(UC_X86_REG_EIP,resume)

    for address in (0x47AC80,0x47A9D0,0x467E00):
        cpu.hook_add(UC_HOOK_CODE,leaf,begin=address,end=address)

    def call(entry,*args):
        cpu.mem_write(stack,struct.pack('<'+'I'*(1+len(args)),end,*args))
        cpu.reg_write(UC_X86_REG_ESP,stack)
        cpu.emu_start(entry,end,count=3000)
        assert cpu.reg_read(UC_X86_REG_EIP)==end
        return cpu.reg_read(UC_X86_REG_EAX)

    for interval, chance, enabled in sorted(settings):
        assert enabled==1
        cpu.mem_write(actor+0x2ac+12,struct.pack('<I',interval))
        cpu.mem_write(actor+0x2ac+40,bytes(4))
        scans.clear()
        for count in range(1,interval+1):
            call(0x47A920,actor)
            assert struct.unpack('<I',cpu.mem_read(actor+0x2ac+40,4))[0]==count%interval
            assert scans==([0x47AC80,0x47A9D0] if count==interval else [])
        cpu.mem_write(actor+0x4ee,struct.pack('<H',19))
        cpu.mem_write(target+2,struct.pack('<H',20))
        cpu.mem_write(actor+0x2ac+19,bytes([chance]))
        for value in (0,49,50,99,108):
            rolls.append(value)
            assert call(0x47B210,actor,target)==int(value%100<chance)
            assert not rolls
    print('Original search cadence and retarget checks passed for',sorted(settings))


if __name__=='__main__':
    main()
