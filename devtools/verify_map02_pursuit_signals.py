"""Run the original job 301 attack programs and check signal and completion ages."""
import hashlib
import json
from pathlib import Path

from verify_sortie_arrow_signals import ROOT, clock_for


def main():
    image = (ROOT / "analysis/hermit_game.exe").read_bytes()
    assert hashlib.sha256(image).hexdigest() == "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
    catalog = json.loads((ROOT / "prototype/assets/school_two/catalog.json").read_bytes())
    skin = catalog["skins"]["job301_v1"]
    clock = clock_for(image, Path(skin["source"]["local_file"]).name, skin["source"]["sha256"])
    poses = skin["actions"]["attack"]
    assert len(poses) == 8
    for facing, pose in poses.items():
        clock.cpu.mem_write(clock.POOL, bytes(88 * 2048))
        clock.call(0x409EF0, clock.OWNER)
        clock.call(0x40A400, clock.OWNER, pose["block"], pose["animation"])
        signals = []
        for age in range(128):
            clock.call(0x40A100, clock.OWNER)
            if clock.cpu.mem_read(clock.OWNER + 9, 1)[0]:
                signals.append(age)
                clock.cpu.mem_write(clock.OWNER + 9, bytes(1))
            if not any(clock.cpu.mem_read(clock.OWNER + 4, 4)) and not clock.nodes():
                break
        assert signals == [23] and age == (48 if facing in ("E", "W") else 53), facing
        print(facing, signals, age)


if __name__ == "__main__":
    main()
