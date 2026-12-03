"""Run the original job 301 attack programs and check signal and completion ages."""
import argparse
import itertools
import hashlib
import json
import struct

from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ESP, UC_X86_REG_EIP
from pathlib import Path

from verify_sortie_arrow_signals import ROOT, clock_for


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    output = {}
    image = (ROOT / "analysis/hermit_game.exe").read_bytes()
    assert hashlib.sha256(image).hexdigest() == "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
    catalog = json.loads((ROOT / "prototype/assets/school_two/catalog.json").read_bytes())
    skin = catalog["skins"]["job301_v1"]
    clock = clock_for(image, Path(skin["source"]["local_file"]).name, skin["source"]["sha256"])
    frames = []
    sounds = []

    def sound(cpu, _address, _size, _context):
        slot, = struct.unpack("<i", cpu.mem_read(cpu.reg_read(UC_X86_REG_ESP) + 4, 4))
        sounds.append((age, slot))

    clock.cpu.hook_add(UC_HOOK_CODE, sound, begin=0x40B990, end=0x40B990)

    def submission(cpu, _address, _size, _context):
        stack = cpu.reg_read(UC_X86_REG_ESP)
        ret, _, index = struct.unpack("<Iii", cpu.mem_read(stack, 12))
        if _address == 0x407870:
            frames.append(index)
        cpu.reg_write(UC_X86_REG_ESP, stack + 12)
        cpu.reg_write(UC_X86_REG_EIP, ret)

    clock.cpu.hook_add(UC_HOOK_CODE, submission, begin=0x407870, end=0x407870)
    clock.cpu.hook_add(UC_HOOK_CODE, submission, begin=0x4079C0, end=0x4079C0)
    poses = skin["actions"]["attack"]
    assert len(poses) == 8
    for facing, pose in poses.items():
        clock.cpu.mem_write(clock.POOL, bytes(88 * 2048))
        clock.call(0x409EF0, clock.OWNER)
        clock.call(0x40A400, clock.OWNER, pose["block"], pose["animation"])
        sounds.clear()
        actual = []
        signals = []
        for age in range(128):
            clock.call(0x40A100, clock.OWNER)
            clock.call(0x40A1E0)
            clock.call(0x40A220, clock.OWNER)
            frames.clear()
            clock.call(0x40A290, clock.ASSET + 0x3000, 0, 0, 2, 3, 1)
            actual.append(tuple(frames))
            if clock.cpu.mem_read(clock.OWNER + 9, 1)[0]:
                signals.append(age)
                clock.cpu.mem_write(clock.OWNER + 9, bytes(1))
            if not any(clock.cpu.mem_read(clock.OWNER + 4, 4)) and not clock.nodes():
                break
        assert signals == [23] and age == (48 if facing in ("E", "W") else 53), facing
        assert sounds == ([(23, 67)] if facing not in ("N", "S") else []), (facing, sounds)
        # All layers share the foot bucket. 40DF20 prepends each submission.
        steps = pose["steps"]
        assert all(1 <= layer["draw_group"] <= 12 for step in steps for layer in step["layers"])
        runs = []
        end = 0
        for submitted, group in itertools.groupby(actual):
            end += len(list(group))
            matches = [i for i, step in enumerate(steps)
                       if sorted(layer["frame"] for layer in step["layers"]) == sorted(submitted)]
            index, = matches
            frames_in_step = [layer["frame"] for layer in steps[index]["layers"]]
            assert len(set(frames_in_step)) == len(submitted)
            runs.append([end, index, [frames_in_step.index(f) for f in reversed(submitted)]])
        key = str(pose["animation"])
        assert output.setdefault(key, runs) == runs
        print(facing, end, sounds)

    path = ROOT / "prototype/data/map02_attack_draws.json"
    if args.write:
        path.write_text(json.dumps(output, separators=(",", ":")) + chr(10), encoding="utf8")
    assert json.loads(path.read_bytes()) == output


if __name__ == "__main__":
    main()
