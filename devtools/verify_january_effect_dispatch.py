"""Execute original aimed-effect selection and the condition-51 installation callback."""
import hashlib
import struct
from pathlib import Path

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_EBP, UC_X86_REG_EIP, UC_X86_REG_ESP


def dispatch(image, skill, reaction, primary, rolls):
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(0x400000, (len(image) + 4095) & ~4095)
    cpu.mem_write(0x400000, image)
    cpu.mem_map(0x10000, 0x10000)
    frame, recipient, metadata = 0x1F000, 0x15000, 0x13000

    def write(address, value):
        cpu.mem_write(address, struct.pack("<I", value))

    # Locals on entry to 488BC0's per-recipient delay selection. Job 1 uses weapon 101.
    write(frame - 0x84, 0x611538 + 16 * skill)
    write(frame - 0x74, 0x6C2DC8 + 72 * skill)
    write(frame - 0x7C, 0x6B2D88 + 64)
    write(frame - 0x70, reaction)
    write(frame - 0x90, recipient)
    write(frame + 0x10, metadata)
    cpu.mem_write(recipient + 2, b"\x09\x00")
    cpu.mem_write(metadata + 3, b"\x09" if primary else b"\x05")
    cpu.reg_write(UC_X86_REG_EBP, frame)
    cpu.reg_write(UC_X86_REG_ESP, frame - 0x200)
    pc = 0x489645
    # Stop at each RNG call, supply the next fixture value, then resume original x86.
    for roll in rolls:
        cpu.emu_start(pc, 0x467E00, count=500)
        assert cpu.reg_read(UC_X86_REG_EIP) == 0x467E00
        sp = cpu.reg_read(UC_X86_REG_ESP)
        pc, = struct.unpack("<I", cpu.mem_read(sp, 4))
        cpu.reg_write(UC_X86_REG_EAX, roll)
        cpu.reg_write(UC_X86_REG_ESP, sp + 12)
    physical_miss = skill == 2 and reaction == 0
    end = 0x4950C0 if physical_miss else 0x46BEB0
    cpu.emu_start(pc, end, count=500)
    assert cpu.reg_read(UC_X86_REG_EIP) == end
    if physical_miss:
        return None
    args = struct.unpack("<IiiiII", cpu.mem_read(cpu.reg_read(UC_X86_REG_ESP) + 4, 24))
    target, effect, x, y, slot, packet = args
    assert (target, slot, packet) == (recipient, 0, frame - 0x14)
    delay, = struct.unpack("<h", cpu.mem_read(packet, 2))
    return effect, x, y, delay


def verify_ward(image):
    callback, = struct.unpack_from("<I", image, 0x218FB8 + 4 * 51)
    assert callback == 0x48FCA0
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(0x400000, (len(image) + 4095) & ~4095)
    cpu.mem_write(0x400000, image)
    cpu.mem_map(0x10000, 0x10000)
    sp, condition, recipient, params = 0x1F000, 0x12000, 0x13000, 0x14000
    cpu.reg_write(UC_X86_REG_ESP, sp)
    cpu.mem_write(sp, struct.pack("<5I", 0, 0, condition, recipient, params))
    record = struct.pack("<4xH2xI2xH", 55, 12345, 77)
    cpu.mem_write(params, record)
    cpu.emu_start(callback, 0x46BEB0, count=200)
    assert cpu.reg_read(UC_X86_REG_EIP) == 0x46BEB0
    assert bytes(cpu.mem_read(condition, 16)) == b"\x33" + record[1:]
    sp = cpu.reg_read(UC_X86_REG_ESP)
    resume, *args = struct.unpack("<7I", cpu.mem_read(sp, 28))
    assert args == [recipient, 1026, 0, 0, 4, 0]
    cpu.reg_write(UC_X86_REG_ESP, sp + 28)
    cpu.emu_start(resume, 0x495130, count=50)
    assert cpu.reg_read(UC_X86_REG_EIP) == 0x495130
    sp = cpu.reg_read(UC_X86_REG_ESP)
    assert struct.unpack("<2I", cpu.mem_read(sp + 4, 8)) == (recipient, 14)


if __name__ == "__main__":
    image = (Path(__file__).resolve().parents[1] / "analysis/hermit_game.exe").read_bytes()
    assert hashlib.sha256(image).hexdigest() == "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
    assert dispatch(image, 75, 1, True, [37, 15, 11]) == (3103, 1, 5, 0)
    assert dispatch(image, 2, 0, True, [37]) is None
    for reaction, base in [(1, 2001), (2, 2001), (3, 2007), (4, 2052)]:
        for variant in range(5):
            assert dispatch(image, 2, reaction, True, [37, 50 + variant]) == (base + variant, 0, 0, 0)
    assert dispatch(image, 2, 3, False, [37, 51]) == (2008, 0, 0, 47)
    for skill, effect in [(11, 3011), (20, 3020)]:
        for reaction in range(5):
            assert dispatch(image, skill, reaction, True, [37, 15, 11]) == (effect, 1, 5, 0)
    verify_ward(image)
    print("33 original aimed-effect cases matched target, effect, offset, delay and RNG order")
    print("Original condition 51 stored its parameters, spawned 1026 in slot 4 and requested notice 14")
