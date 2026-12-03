"""Read original DxAnim owner bytes +9/+10 throughout the 11/20 actor and target programs."""
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import dxanim_lib as dx
from fx_export import SOURCE
from sortie_effect_clock import AttachedEffectClock


ARCHIVES = {
    "A0A.BIN": ("9d3157608c29b1d3b9a118ba7a3c3d2ac85e3e4be6db7c9b0424be093b7fdc71", 16, 28),
    "A1A.BIN": ("4cc024015e95e0d2c08f083c53770c4c925ff7fab9b0b188b6da622bf7803b85", 16, 27),
    "C0A.BIN": ("58762d296026d54b47531ba26b42fe5aa2eea3082eb5b962fd2236f4a5c92034", 21, 29),
    "C1A.BIN": ("ee6e540508995673c0458eb3b3d512b7ff97ad6ce67f58dfbb232c41155dd304", 21, 34),
}
EFFECT_SHA = "9c0a8896610e8168f324bc0ca91bc7e860024a8e54cf713db8ad33c2f8906106"


def clock_for(image, name, sha):
    data = (SOURCE.parent / name).read_bytes()
    assert hashlib.sha256(data).hexdigest() == sha
    return AttachedEffectClock(image, data, dx.parse_dxanim(data))


def signals(clock, number, attached=False):
    clock.cpu.mem_write(clock.POOL, bytes(88 * 2048))
    clock.call(0x409EF0, clock.OWNER)
    if attached:
        clock.call(0x465140, clock.OWNER, clock.ASSET, number, 0, 0, 7)
    else:
        clock.call(0x40A400, clock.OWNER, 1, number)
    events = []
    for age in range(128):
        if age or not attached:
            clock.call(0x40A100, clock.OWNER)
        hit, damage = clock.cpu.mem_read(clock.OWNER+9, 2)
        if hit or damage:
            events.append((age, hit, damage))
            clock.cpu.mem_write(clock.OWNER+9, bytes(2))
        if bytes(clock.cpu.mem_read(clock.OWNER+4, 4)) == bytes(4) and not clock.nodes():
            return events
    raise AssertionError("unterminated arrow program")


def main():
    image = (ROOT / "analysis/hermit_game.exe").read_bytes()
    assert hashlib.sha256(image).hexdigest() == "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
    table = json.loads((ROOT / "prototype/data/sortie_sync.json").read_bytes())
    for archive, (sha, first, expected) in ARCHIVES.items():
        clock = clock_for(image, archive, sha)
        for program in range(first, first+5):
            assert signals(clock, program) == [(expected, 1, 0)]
            assert table[f"{archive}/1/{program}"] == expected
        print(f"{archive} block 1, programs {first}..{first+4}: attack flag at {expected}")
    clock = clock_for(image, "EFCT.BIN", EFFECT_SHA)
    for effect, expected in [(3011, 3), (3020, 0)]:
        assert signals(clock, effect, attached=True) == [(expected, 0, 1)]
        print(f"EFCT {effect}: damage flag at {expected}")


if __name__ == "__main__":
    main()
