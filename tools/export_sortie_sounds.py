"""Extract timed battle WAV requests from original unit and EFCT animation programs."""
import json
import struct
import hashlib
from pathlib import Path
from fx_export import ROOT, SOURCE
import dxanim_lib as dx


def sound_paths():
    exe = (ROOT / "analysis/hermit_game.exe").read_bytes()
    assert hashlib.sha256(exe).hexdigest() == "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
    # 458FF0 supplies bank 1 with the pointer table at 60CB40.
    paths = []
    for i in range(120):
        addr, = struct.unpack_from("<I", exe, 0x20CB40 + 4*i)
        offset = addr - 0x400000
        value = exe[offset:exe.index(0, offset)].decode("ascii")
        if not value:
            break
        name = value.replace("\\", "/").upper().removeprefix("DATA/")
        assert (SOURCE.parent.parent / name).is_file(), name
        paths.append(name)
    assert len(paths) == 112
    return paths


def build():
    paths = sound_paths()
    tracks = {}
    for file in sorted(SOURCE.parent.glob("*.BIN")):
        programs = dx.parse_program_blocks(file.read_bytes())
        # Only programs containing a sound or a call into a child can emit audio.
        bank = {}
        for block, rows in enumerate(programs[:3]):
            for animation, row in enumerate(rows):
                if not any(op['opcode'] in (1, 2) for op in row):
                    continue
                track = {"events": []}
                if any(op["opcode"] == 1 and op["child_animation"] >= len(programs[3]) for op in row):
                    continue  # Unused programs may reference absent child indices.
                dx.interpret_signals(programs, block, animation, sound_track=track)
                if track["events"]:
                    assert all(0 <= sound < len(paths) for _, sound in track["events"])
                    bank[str(1000*(block+1)+animation)] = track
        if bank:
            tracks[file.name.upper()] = bank
    return {"paths": paths, "tracks": tracks}


if __name__ == "__main__":
    out = ROOT / "prototype/data/sortie_sounds.json"
    out.write_bytes((json.dumps(build(), separators=(",", ":"))+"\n").encode())
