"""Compare exported steps to the original draw submissions before texture upload."""
import json
import struct
import sys
from pathlib import Path

from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from export_sortie_light import AttachedEffectClock, EFCT_SHA256, EXE, EXE_SHA256, OUTPUT, SOURCE, checked_bytes
import dxanim_lib as dx


def run():
    image = checked_bytes(EXE, EXE_SHA256)
    data = checked_bytes(SOURCE, EFCT_SHA256)
    offsets = dx.parse_dxanim(data)
    machine = AttachedEffectClock(image, data, offsets)
    cpu = machine.cpu
    # Observe texture binding and graphics submission at their call boundaries.
    # The original descriptor lookup, sort and coordinate instructions all run.
    sprite = machine.ASSET + 0x3000
    commands = []
    sound_calls = []
    age = 0
    frame = -1

    def inspect(mu, address, size, user_data):
        nonlocal frame
        stack = mu.reg_read(UC_X86_REG_ESP)
        ret, a, b = struct.unpack("<Iii", mu.mem_read(stack, 12))
        if address == 0x40B990:
            sound_calls.append((age, a))
            return
        if address == 0x407870:
            frame = b
        else:
            assert address == 0x4079C0 and mu.reg_read(UC_X86_REG_ECX) == sprite
            work = mu.mem_read(sprite, 0x78)
            bucket, = struct.unpack_from("<H", work, 0x76)
            assert frame >= 0
            commands.append((bucket, frame, a, b, work[0x5C], work[0x67]))
        # Both external sprite methods take two words and return to DxAnim.
        mu.reg_write(UC_X86_REG_ESP, stack + 12)
        mu.reg_write(UC_X86_REG_EIP, ret)

    for address in (0x407870, 0x4079C0, 0x40B990):
        cpu.hook_add(UC_HOOK_CODE, inspect, begin=address, end=address)
    clips = json.loads(OUTPUT.read_bytes())["clips"]
    tracks = json.loads((OUTPUT.parent / "sortie_sounds.json").read_bytes())["tracks"]["EFCT.BIN"]
    sound_checked = 0
    checked = 0
    for key, clip in clips.items():
        cpu.mem_write(machine.POOL, bytes(88 * 2048))
        machine.call(0x409EF0, machine.OWNER)
        age = 0
        sound_calls.clear()
        machine.call(0x465140, machine.OWNER, machine.ASSET, int(key), 0, 0, 7)
        frames = [s["layers"] for s in clip["steps"] for _ in range(s["duration_ticks"])]
        loop = clip["loop_from"]
        if loop is not None:
            start = sum(s["duration_ticks"] for s in clip["steps"][:loop])
            frames.extend(frames[start:])
        else:
            frames.append([])
        for age, rows in enumerate(frames):
            if age:
                machine.call(0x40A100, machine.OWNER)
            commands.clear()
            machine.call(0x40A1E0)
            machine.call(0x40A220, machine.OWNER)
            machine.call(0x40A290, sprite, 0, 0, 2, 3, 1)
            # 40DF20 prepends; 40E330 walks higher buckets before lower.
            actual = sorted(reversed(commands), key=lambda r: -r[0])
            expected = [(3 if r[5] == 0 else 1 if r[5] >= 13 else 2,
                         r[0], r[1], r[2], r[6], r[7]) for r in rows]
            assert actual == sorted(expected, key=lambda r: -r[0]), (key, age, actual, expected)
            checked += 1
        track = tracks.get(key, {})
        expected_sounds = []
        for tick in range(len(frames)):
            local = tick
            if "loop" in track and tick >= track["loop"]:
                local = track["loop"] + (tick - track["loop"]) % track["period"]
            expected_sounds.extend((tick, slot) for t, slot in track.get("events", []) if t == local)
        assert sound_calls == expected_sounds, (key, sound_calls, expected_sounds)
        sound_checked += len(sound_calls)
        if key == "3073":
            assert sound_calls == [(3, 42)], sound_calls
            assert [r[0] for r in frames[37]] == [245]
            assert [r[0] for r in frames[48]] == [247]
            assert all(not rows for rows in frames[49:])
    print(f"{sound_checked} original sound requests")
    print(f"{len(clips)} attached EFCT programs, {checked} original draw lists, including loop repeats and retirement")


if __name__ == "__main__":
    run()
