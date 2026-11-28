"""Check tactical skill HUD clicks against the original input handler."""
import hashlib
import struct

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

from tools.tactics_exit_emulation import BASE, SOURCE, SOURCE_SHA256


def main():
    image = SOURCE.read_bytes()
    assert hashlib.sha256(image).hexdigest() == SOURCE_SHA256
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(BASE, (len(image) + 4095) & ~4095)
    cpu.mem_write(BASE, image)
    ctrl, actor, record, keys = 0x2000000, 0x2180000, 0x2181000, 0x2182000
    stack, stop = 0x2190000, 0x21A0000
    cpu.mem_map(ctrl, 0x200000)
    cpu.mem_write(actor + 600, struct.pack("<I", record))
    # No shift key is pressed. Stub the compiler's stack check.
    cpu.mem_write(0x4128F0, bytes.fromhex("31 c0 c3"))
    cpu.mem_write(0x56CE80, bytes.fromhex("c3"))

    def click(x, y):
        cpu.mem_write(stack, struct.pack("<7I", stop, actor, 1, x, y, 0, keys))
        cpu.reg_write(UC_X86_REG_ESP, stack)
        cpu.reg_write(UC_X86_REG_ECX, ctrl)
        cpu.emu_start(0x49B6A0, stop, count=2000)
        assert cpu.reg_read(UC_X86_REG_EIP) == stop

    for index, x in enumerate((480, 518, 556, 594, 646, 684, 722, 760)):
        cpu.mem_write(record + 0x9D, bytes((0, 255)))
        click(x, 626)
        assert bytes(cpu.mem_read(record + 0x9D, 2)) == bytes((0, index))
        for expected_mode in (1, 0):
            click(431, 626)
            assert bytes(cpu.mem_read(record + 0x9D, 2)) == bytes((expected_mode, index))
    print("8 original skill HUD slots and 16 mode transitions verified")


if __name__ == "__main__":
    main()
