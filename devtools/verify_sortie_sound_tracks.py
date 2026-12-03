"""Execute every exported sound-bearing main DxAnim program and compare its WAV requests."""
import json
import struct
import sys
from pathlib import Path

from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ESP

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import dxanim_lib as dx
from export_sortie_light import AttachedEffectClock, checked_bytes, EXE, EXE_SHA256, SOURCE


def verify_archive(image, path, tracks):
    data = path.read_bytes()
    clock = AttachedEffectClock(image, data, dx.parse_dxanim(data))
    samples = []

    def capture(cpu, _address, _size, _context):
        argument = cpu.reg_read(UC_X86_REG_ESP) + 4
        slot, = struct.unpack("<i", cpu.mem_read(argument, 4))
        samples.append((tick, slot))

    clock.cpu.hook_add(UC_HOOK_CODE, capture, begin=0x40B990, end=0x40B990)
    requests = updates = 0
    for key, track in tracks.items():
        samples.clear()
        expected = []
        tick = 0
        block, index = divmod(int(key), 1000)
        clock.cpu.mem_write(clock.POOL, bytes(88 * 2048))
        clock.call(0x409EF0, clock.OWNER)
        clock.call(0x40A400, clock.OWNER, block - 1, index)
        loop, period = track.get("loop", 0), track.get("period", 0)
        for tick in range(10000):
            clock.call(0x40A100, clock.OWNER)
            local = loop + (tick - loop) % period if period and tick >= loop else tick
            expected.extend((tick, slot) for when, slot in track["events"] if when == local)
            if period and tick >= loop + period * 2:
                break
            if bytes(clock.cpu.mem_read(clock.OWNER + 4, 4)) == bytes(4) and not clock.nodes():
                break
        else:
            raise ValueError(f"{path.name}/{key} exceeded the observation limit")
        if samples != expected:
            raise ValueError((path.name, key, samples[:8], expected[:8]))
        updates += tick + 1
        requests += len(samples)
    return requests, updates


def main():
    image = checked_bytes(EXE, EXE_SHA256)
    tracks = json.loads((ROOT / "prototype/data/sortie_sounds.json").read_bytes())["tracks"]
    requests = updates = 0
    for name, bank in tracks.items():
        count, duration = verify_archive(image, SOURCE.parent / name, bank)
        requests += count
        updates += duration
    print(f"{len(tracks)} archives, {sum(map(len, tracks.values()))} sound tracks, "
          f"{updates} original updates, {requests} matching WAV requests")


if __name__ == "__main__":
    main()
