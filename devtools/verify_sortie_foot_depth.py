"""Hash real draw lists for an original idle D1A character and its five EFCT slots."""
import hashlib
import json
import struct
import sys
from pathlib import Path

from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EBP, UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import dxanim_lib as dx
from export_sortie_light import AttachedEffectClock, EFCT_SHA256, EXE, EXE_SHA256, OUTPUT, SOURCE, checked_bytes


def run():
    data = checked_bytes(SOURCE, EFCT_SHA256)
    machine = AttachedEffectClock(checked_bytes(EXE, EXE_SHA256), data, dx.parse_dxanim(data))
    body_asset = machine.ASSET + 0x5000
    body = machine.ASSET + 0x900
    archive = 0x14000000
    actor_data = checked_bytes(SOURCE.parent / "D1A.BIN", "6262a9fa80b112389ee5a9d2d61aee6526f87130e7ce2e828619e7c095979a5b")
    offsets = dx.parse_dxanim(actor_data)
    cpu = machine.cpu
    cpu.mem_map(archive, (offsets[6] + 4095) & ~4095)
    cpu.mem_write(archive, actor_data[:offsets[6]])
    cpu.mem_write(body_asset, struct.pack("<6I", archive, *(archive + o for o in offsets[:5])))
    cpu.mem_write(body_asset + 0x1C, struct.pack("<I", archive + offsets[5]))
    # Distinguish the source texture banks at the draw boundary.
    cpu.mem_write(body_asset + 0x28, struct.pack("<I", 1))
    machine.call(0x409EF0, body)
    cpu.mem_write(body + 0x1C, struct.pack("<I", body_asset))
    machine.call(0x409FF0, body, 0, 4, 0)
    slots = [machine.OWNER + n * 88 for n in range(5)]
    sprite = machine.ASSET + 0x3000
    commands = []
    bank = frame = -1

    def observe(mu, address, size, arg):
        nonlocal bank, frame
        stack = mu.reg_read(UC_X86_REG_ESP)
        ret, a, b = struct.unpack("<Iii", mu.mem_read(stack, 12))
        if address == 0x407870:
            bank, frame = a, b
        else:
            props = mu.mem_read(mu.reg_read(UC_X86_REG_ECX), 0x78)
            bucket, = struct.unpack_from("<H", props, 0x76)
            commands.append((bucket, bank, frame, a, b, props[0x5C], props[0x67]))
        mu.reg_write(UC_X86_REG_ESP, stack + 12)
        mu.reg_write(UC_X86_REG_EIP, ret)

    for address in (0x407870, 0x4079C0):
        cpu.hook_add(UC_HOOK_CODE, observe, begin=address, end=address)
    digest = hashlib.sha256()
    clips = json.loads(OUTPUT.read_bytes())["clips"]
    count = 0
    for key in sorted(map(int, clips)):
        for slot in (0, 1, 4):
            cpu.mem_write(machine.POOL, bytes(88 * 2048))
            for owner in slots:
                machine.call(0x409EF0, owner)
            machine.call(0x465140, slots[slot], machine.ASSET, key, 0, 0, 7)
            age = 0
            for step in clips[str(key)]["steps"]:
                commands.clear()
                machine.call(0x40A1E0)
                for owner in [body, *slots]:
                    machine.call(0x40A220, owner)
                machine.call(0x40A290, sprite, 0, 0, 2, 3, 1)
                draws = sorted(reversed(commands), key=lambda c: -c[0])
                if (key, slot, age) == (2045, 0, 0):
                    assert draws == [(2, 0, 845, -1, -46, 2, 255), (2, 1, 12, -20, -55, 0, 255),
                                     (2, 0, 857, -40, -28, 2, 255)], draws
                # Hash the exact rendered sequence, including the character and empty steps.
                digest.update(struct.pack("<3i", key, slot, age))
                for row in draws:
                    digest.update(struct.pack("<7i", *row))
                count += 1
                for _ in range(step["duration_ticks"]):
                    machine.call(0x40A100, slots[slot])
                    age += 1
    expected_digest = "fffa4d137d6960d8e780656251505526d2e3fc94bd14fdeb662f32c9df7fee16"
    assert digest.hexdigest() == expected_digest, digest.hexdigest()
    print(f"{count} body/slot render lists, SHA-256 {digest.hexdigest()}")

    # Execute 46CBD0's coordinate, depth and complete body/slot submission blocks
    # for two visible units. Visibility, status labels and HUD draws are outside this probe.
    scene = 0x15000000
    cpu.mem_map(scene, 0xE0000)
    cpu.mem_write(scene + 0x2A6E8, struct.pack("<I", machine.ASSET))
    units = [machine.ASSET + 0x6000, machine.ASSET + 0x7000]
    cpu.mem_write(machine.POOL, bytes(88 * 2048))
    for index, unit in enumerate(units):
        cpu.mem_write(unit + 0x44, struct.pack("<I", body_asset))
        cpu.mem_write(unit + 0x2EC, struct.pack("<II", 100 << 16, (120 + 16 * index) << 16))
        machine.call(0x409EF0, unit + 0x48)
        cpu.mem_write(unit + 0x48 + 0x1C, struct.pack("<I", body_asset))
        machine.call(0x409FF0, unit + 0x48, 0, 4, 0)
        for slot in range(5):
            machine.call(0x409EF0, unit + 0xA0 + slot * 88)
    machine.call(0x465140, units[0] + 0xA0, machine.ASSET, 2045, 0, 0, 7)
    for sequence in (units, units[::-1]):
        commands.clear()
        for unit in sequence:
            base = machine.ASSET + 0x17000
            cpu.mem_write(base + 8, struct.pack("<I", unit))
            cpu.mem_write(base - 4, struct.pack("<I", scene))
            cpu.reg_write(UC_X86_REG_EBP, base)
            cpu.reg_write(UC_X86_REG_ESP, base - 0x100)
            for start, end in ((0x46CC69, 0x46CCAA), (0x46CCD9, 0x46CCFA), (0x46CFB2, 0x46D036)):
                cpu.emu_start(start, end, count=100000)
                assert cpu.reg_read(UC_X86_REG_EIP) == end
        draws = sorted(reversed(commands), key=lambda c: -c[0])
        assert draws == [(1618,0,845,99,104,2,255), (1618,1,12,80,95,0,255),
                         (1618,0,857,60,122,2,255), (1602,1,12,80,111,0,255)], draws
    print("46CBD0 feet 150/166: buckets 1618/1602, both unit submission orders matched")


if __name__ == "__main__":
    run()
