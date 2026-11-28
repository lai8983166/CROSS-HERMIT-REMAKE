"""Exercise the original weekly offer scan and cross-check disabled and dungeon routes."""
import hashlib
import struct

from unicorn import UC_ARCH_X86, UC_HOOK_CODE, UC_MODE_32, Uc
from unicorn.x86_const import UC_X86_REG_EIP, UC_X86_REG_ESP

from devtools.m3_map_routes import routes
from tools.tactics_exit_emulation import BASE, SOURCE, SOURCE_SHA256


def main():
    raw = SOURCE.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SOURCE_SHA256
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(BASE, max(0x400000, (len(raw) + 4095) & ~4095))
    cpu.mem_write(BASE, raw)
    stack, end = 0x2000000, 0x2100000
    cpu.mem_map(stack, 0x10000)
    cpu.mem_map(end, 4096)
    cpu.mem_write(0x4A9D90, b'\xc2\x04\x00')
    cpu.mem_write(0x56CE80, b'\xc3')
    offers = []

    def offered(machine, _address, _size, _user):
        top = machine.reg_read(UC_X86_REG_ESP)
        offers.append(struct.unpack('<H', machine.mem_read(top + 4, 2))[0])

    cpu.hook_add(UC_HOOK_CODE, offered, begin=0x4A9D90, end=0x4A9D90)
    for month in range(4, 16):
        for week in range(1, 6):
            offers.clear()
            cpu.mem_write(0x7A55FC, bytes(101))
            cpu.mem_write(0x7A528E, struct.pack('<hh', month, week))
            top = stack + 0xff00
            cpu.mem_write(top, struct.pack('<I', end))
            cpu.reg_write(UC_X86_REG_ESP, top)
            cpu.emu_start(0x4A17B0, end, count=15000)
            assert cpu.reg_read(UC_X86_REG_EIP) == end
            assert 42 not in offers and 43 not in offers
            assert (48 in offers) == ((month, week) == (13, 5))
    projection = routes()
    for task, choice in ((42,68), (43,69)):
        assert dict(projection[f'MAP{task}']) == {
            'scenes':[task], 'school':[(task,task)], 'network':[(choice,task)]}
    layers = sorted((scene, name) for name, route in projection.items()
                    for task, scene in route['school'] if task == 48)
    assert layers == [(n, f'MAP{65+(n-48)%5}' if n < 68 else 'MAP64') for n in range(48,69)]
    print('60 original weekly offer scans: no 42/43, 48 opens only 13/5. '
          'MAP42/43: only scenes 42/43 and network entries 68/69. Dungeon 48: scenes 48-68.')


if __name__ == '__main__':
    main()
