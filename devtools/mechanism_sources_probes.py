"""Read-only x86 checks of record construction and status dispatch, without OS I/O."""
from collections import Counter
from hashlib import sha256
import json
from struct import pack, unpack_from

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import (
    UC_X86_REG_EAX, UC_X86_REG_EBP, UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP,
)

if __package__:
    from .mechanism_probes import CTRL, EXPECTED, RECORD, RETURN, ROOT, STACK, need
    from .mechanism_sources import _presets, _scene_sources
else:
    from mechanism_probes import CTRL, EXPECTED, RECORD, RETURN, ROOT, STACK, need
    from mechanism_sources import _presets, _scene_sources


def run():
    image = (ROOT/'analysis/hermit_game.exe').read_bytes()
    need(sha256(image).hexdigest() == EXPECTED, 'original image')
    uc = Uc(UC_ARCH_X86, UC_MODE_32)
    uc.mem_map(0x400000, (len(image)+4095) & ~4095)
    uc.mem_write(0x400000, image)
    uc.mem_map(CTRL, 0x400000)
    frame, prep = STACK+0x1000, 0x7f4518
    seen = []

    def write(addr, fmt, *values):
        uc.mem_write(addr, pack('<'+fmt, *values))

    def read(addr):
        return unpack_from('<I', uc.mem_read(addr, 4))[0]

    def visit(machine, pc, size, data):
        seen.append(pc)
        if pc in (0x424f80, 0x465140):
            machine.emu_stop()

    for pc in (0x424f80, 0x465140, 0x48b2e0, 0x48b60e, 0x48c3d0, 0x490180, 0x48f840, 0x48f9d0):
        uc.hook_add(UC_HOOK_CODE, visit, begin=pc, end=pc)

    def execute(start, *args, end=RETURN, stop=None):
        seen.clear()
        write(STACK, 'I'*(1+len(args)), RETURN, *args)
        uc.reg_write(UC_X86_REG_EBP, frame)
        uc.reg_write(UC_X86_REG_ESP, STACK)
        uc.reg_write(UC_X86_REG_ECX, CTRL)
        uc.emu_start(start, end, count=200000)
        pc = uc.reg_read(UC_X86_REG_EIP)
        need(pc == (stop or end), (f'{start:X}', args, f'{pc:X}'))

    # One original conversion per distinct address. Never force an assertion to return.
    results = Counter()
    for ptr, effect in _scene_sources(image).items():
        execute(0x4da450, ptr, RECORD, stop=0x424f80 if effect is None else None)
        if effect is None:
            need(read(uc.reg_read(UC_X86_REG_ESP)) == 0x4e00b9, f'template assertion {ptr:X}')
            results['assert_4E00B4'] += 1
        else:
            need(uc.mem_read(RECORD+0x45, 1)[0] == effect, f'template effect {ptr:X}')
            results[str(effect)] += 1

    presets = _presets(image)
    for mode in (0, 1):
        for scene in range(400):
            write(0x7f4488, 'H2xBB', scene, mode, 0)
            uc.mem_write(prep, b'\x2d'*0x3700)
            execute(0x452cf0)
            rows = [] if mode else presets.get(scene, [])
            need(uc.reg_read(UC_X86_REG_EAX) == bool(rows) and
                 uc.mem_read(0x7f448d, 1)[0] == len(rows), ('preset selection', mode, scene))
            values = uc.mem_read(prep, 0x3700)[0x45::176]
            need(values == bytes(len(rows)) + b'\x2d'*(80-len(rows)), ('preset copy', mode, scene))

    # Start immediately after the file call. Both flags and the destination come from 4D84A1.
    save = (ROOT/'analysis/downloaded_saves/atwiki-all-characters.SAV').read_bytes()
    need(sha256(save).hexdigest() == '9e9fe2beb7420f494d0e1b8ace86eaf49fc86380f5126bc13e9f7937b19d14eb',
         'archived v7 input')
    uc.mem_write(RECORD, save)
    write(frame-24, 'I', RECORD)
    write(frame-12, 'I', 0x7a50e8)
    write(frame+0x10, 'II', 1, 1)
    execute(0x4d75eb, end=0x4d7692)
    need(uc.mem_read(0x7e17e8, 65*0x4a0) == save[0x175c4:0x175c4+65*0x4a0], 'loaded characters')
    jobs = [n for n in range(65) if unpack_from('<H', save, 0x175c4+n*0x4a0+6)[0]]
    need(len(jobs) == 36, 'characters with job')
    for n in jobs:
        write(prep+0x45, 'B', 45)
        execute(0x4b9340, n, 0)
        need(uc.mem_read(prep+0x45, 1) == b'\0', ('derived record', n))

    # These are separate instruction spans with declared inputs. No file open, transport,
    # completed unit construction, hit test or player action is assumed.
    unit, target = CTRL+0x190, RECORD+0x5000
    actor, record = unit+0x80aec, unit+0xd0c2c
    sites = ((0x489901, 0x489933), (0x48ad78, 0x48ada7),
             (0x48b02b, 0x48b05d), (0x48b168, 0x48b197))
    samples = []
    for path in ('496926', '448A30'):
        for status in (0, 21, 45, 128, 255):
            row = bytearray(presets[76][0])
            row[0x45], row[0x98] = status, 42
            uc.mem_write(prep, bytes(176))
            if path == '496926':
                write(frame-4, 'I', unit)
                write(unit+0x117c40, 'I', RECORD)
                uc.mem_write(RECORD, bytes(0x378c))
                uc.mem_write(RECORD+0x8c, bytes(row))
                execute(0x496926, end=0x4969bd)
                row[0x98] = 0
                need(uc.mem_read(prep, 176) == row, 'replay copy')
                stored = status
            else:
                uc.mem_write(CTRL+0x1c30, bytes(row))
                execute(0x448a30, end=0x448aea)
                need(uc.mem_read(prep, 176) == row, 'roster copy')
                execute(0x452130, prep)
                stored = min(127, status)
            write(frame-8, 'II', 0, CTRL)
            uc.mem_write(actor, bytes(0x520))
            uc.mem_write(actor+0x14, b'\x15'*0x30)
            execute(0x4533b8, end=0x4681ab)
            need(read(actor+0x258) == record and uc.mem_read(record+0x45, 1)[0] == stored and
                 uc.mem_read(actor+0x14, 0x30) == bytes(0x30), ('unit binding', path, status))
            for start, end in sites:
                uc.mem_write(target, bytes(0x1000))
                write(target, 'H', 1)
                write(target+0x258, 'I', target+0x600)
                write(target+0x60f, 'B', 1)
                write(frame-4, 'I', unit)
                write(frame-0x90, 'I', target)
                write(frame+8, 'III', actor, target, target+0x800)
                write(target+0x804, 'H', 36)
                execute(start, end=end, stop=0x465140 if status == 45 else None)
                if status == 45:
                    need(seen == [0x48b2e0, 0x48c3d0, 0x490180, 0x48f9d0, 0x465140] and
                         uc.mem_read(target+0x34, 1)[0] == 45 and read(target+0x3c) == 3960,
                         ('slot 2', path, start))
                else:
                    need(seen == [0x48b2e0, 0x48b60e] and uc.mem_read(target+0x14, 0x30) == bytes(0x30),
                         ('default', path, status, start))
            samples.append([path, status, stored, uc.mem_read(target+0x34, 1)[0], read(target+0x3c)])
    return {'templates': dict(results), 'preset_tests': 800, 'save_characters_with_job': len(jobs),
            'read_sites': [f'{end-5:X}' for _, end in sites],
            'columns': ['copy_start', 'input', 'bound', 'slot_2', 'duration'], 'per_site': samples}


if __name__ == '__main__':
    print(json.dumps(run(), sort_keys=True))
