"""Replay original 32-bit school save hydration, post-load repair, inheritance and save."""
import argparse
import hashlib
import struct
from pathlib import Path

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP
from tools.tactics_exit_emulation import BASE, TASK, STACK, RETURN, SOURCE, SOURCE_SHA256

SCHOOL = 0x7a50e8
SIZE = 198356
SETTINGS = 0x7aaf7c - SCHOOL
SETTINGS_SIZE = 0x11730


def replay(raw, environment=None):
    image = SOURCE.read_bytes()
    if hashlib.sha256(image).hexdigest() != SOURCE_SHA256:
        raise ValueError('original executable identity differs')
    if (len(raw) != SIZE or struct.unpack_from('<H', raw)[0] != 7
            or struct.unpack_from('<I', raw, 4)[0] > 0x10002):
        raise ValueError('expected original v7 save')
    checksum, = struct.unpack_from('<i', raw, 44)
    if sum(memoryview(raw[:44] + raw[48:]).cast('b')) != checksum:
        raise ValueError('invalid source checksum')
    if struct.unpack_from('<hh', raw, 0x7a528e-SCHOOL) != (15, 5):
        raise ValueError('school submission requires month 15 week 5')
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(BASE, (len(image) + 4095) & ~4095)
    cpu.mem_write(BASE, image)
    for address, size in [(TASK, 0x100000), (STACK, 0x100000), (RETURN, 4096)]:
        cpu.mem_map(address, size)
    result = []

    def boundary(uc, address, size, data):
        sp = uc.reg_read(UC_X86_REG_ESP)
        ret, name, buffer, length = struct.unpack('<4I', uc.mem_read(sp, 16))
        if address == 0x42add0:
            uc.mem_write(buffer, raw)
        elif address == 0x42af00:
            if length != SIZE:
                raise ValueError('original writer size differs')
            result.append(bytes(uc.mem_read(buffer, length)))
        uc.reg_write(UC_X86_REG_ESP, sp + 4)
        uc.reg_write(UC_X86_REG_EIP, ret)

    for address in (0x42add0, 0x42af00, 0x56ce80):
        cpu.hook_add(UC_HOOK_CODE, boundary, begin=address, end=address)

    def call(address, *args):
        sp = STACK + 0xf0000
        cpu.mem_write(sp, struct.pack('<'+'I'*(len(args)+1), RETURN, *args))
        cpu.reg_write(UC_X86_REG_ECX, TASK)
        cpu.reg_write(UC_X86_REG_ESP, sp)
        try:
            cpu.emu_start(address, RETURN, count=30_000_000)
        except Exception as exc:
            raise RuntimeError(f'{address:x} stopped at {cpu.reg_read(UC_X86_REG_EIP):x}') from exc
        if cpu.reg_read(UC_X86_REG_EIP) != RETURN:
            raise ValueError(f'instruction budget exceeded for {address:x}')

    # The writer uses the environment's live settings mirror. Its default here
    # is the incoming file's mirror, explicitly independent of the OS profile.
    mirror = environment if environment is not None else raw
    if len(mirror) != SIZE:
        raise ValueError('settings environment requires a complete save')
    cpu.mem_write(0x7f7c18, mirror[SETTINGS:SETTINGS+SETTINGS_SIZE])
    call(0x4d75a0, TASK+32, SCHOOL, 1, 1)
    call(0x49e8f0)
    call(0x49ee30)
    call(0x4d7720, TASK+32)
    if len(result) != 1:
        raise ValueError('expected one original save write')
    return result[0]


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--settings-save', type=Path)
    args = parser.parse_args()
    output = replay(args.source.read_bytes(), args.settings_save.read_bytes() if args.settings_save else None)
    with args.output.open('xb') as stream:
        stream.write(output)
    print(hashlib.sha256(output).hexdigest(), args.output)
