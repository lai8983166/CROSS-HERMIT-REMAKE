"""Build compact 50E draw runs directly from original per-clock submissions."""
import argparse
import hashlib
import itertools
import json
import struct
import sys

from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

from verify_map02_sentry_signals import ROOT, SLOTS, original, select, step
from verify_sortie_recovery_poses import dx

sys.path.insert(0, str(ROOT))
from tools.school_first_unit_animation_catalog import normalize_palette

OUTPUT = ROOT / "prototype/data/map02_sentry_draws.json"


def pixels():
    skin = json.loads((ROOT / "prototype/assets/school_two/catalog.json").read_bytes())["skins"]["job383_v1"]
    raw = (ROOT / skin["source"]["local_file"]).read_bytes()
    offsets = dx.parse_dxanim(raw)
    images = dx.parse_container(raw, offsets[6])[2]
    palettes = dx.parse_container(raw, offsets[7])[2]
    external = offsets[7] + palettes[skin["palette_variant"]-1]
    result = {}
    for frame, offset in enumerate(images):
        at = offsets[6]+offset
        indices = dx.decode_bmp(raw, at)[2]
        start = at+54 if raw[offsets[8]+frame] else external
        palette = normalize_palette(raw[start:start+1024])
        rgba = b"".join(palette[i*4:i*4+3][::-1]+bytes([255 if i else 0]) for i in indices)
        result[frame] = hashlib.sha256(rgba).hexdigest()
    return result


def build():
    _, machine = original()
    draws, sounds = [], []
    frame = None

    def capture(cpu, address, _size, _context):
        nonlocal frame
        stack = cpu.reg_read(UC_X86_REG_ESP)
        ret, a, b = struct.unpack("<Iii", cpu.mem_read(stack, 12))
        if address == 0x40B990:
            sounds.append(a)
            return
        if address == 0x407870:
            frame = b
        else:
            obj = cpu.reg_read(UC_X86_REG_ECX)
            desc = cpu.mem_read(obj, 0x78)
            assert desc[0x76] == 2 and desc[0x5C] in (0, 2)
            draws.append([frame, a, b, desc[0x58] >> 4 & 3, desc[0x5C], desc[0x67]])
        cpu.reg_write(UC_X86_REG_ESP, stack+12)
        cpu.reg_write(UC_X86_REG_EIP, ret)

    for address in (0x407870, 0x4079C0, 0x40B990):
        machine.cpu.hook_add(UC_HOOK_CODE, capture, begin=address, end=address)
    hashes = pixels()
    digest = hashlib.sha256()
    tracks, actions = [], {}
    for action in (1, 2, 7, 15, 24):
        ids = []
        for direction in sorted(SLOTS):
            select(machine, action, direction)
            samples, events = [], []
            for age in range(41 if action == 7 else 384):
                sounds.clear()
                step(machine)
                draws.clear()
                machine.call(0x40A290, machine.ASSET+0x3000, 0, 0, 2, 3, 1)
                layers = draws[::-1]  # same foot bucket, prepended by 40DF20
                assert layers[0][4] == 0 and all(layer[4] == 2 for layer in layers[1:])
                samples.append(layers)
                events.extend([age, slot] for slot in sounds)
                line = [action, direction, age, sounds, [layer+[hashes[layer[0]]] for layer in layers]]
                digest.update((json.dumps(line, separators=(",", ":"))+"\n").encode())
            period = next(i for i in range(1, len(samples)+1) if samples[i:] == samples[:-i])
            assert action == 7 or period <= len(samples)//3
            assert all(age == 0 and slot == 76 for age, slot in events)
            runs, end = [], 0
            for layers, group in itertools.groupby(samples[:period]):
                end += len(list(group))
                runs.append([end, layers])
            track = {"runs": runs, "events": events}
            if track not in tracks:
                tracks.append(track)
            ids.append(tracks.index(track))
        actions[str(action)] = ids
    print(len(tracks), "tracks", digest.hexdigest())
    return {"actions": actions, "tracks": tracks}


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    result = build()
    if args.write:
        OUTPUT.write_text(json.dumps(result, separators=(",", ":"))+"\n", encoding="utf8")
    assert json.loads(OUTPUT.read_bytes()) == result
