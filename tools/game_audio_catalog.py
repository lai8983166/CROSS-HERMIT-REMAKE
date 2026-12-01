"""Extract tactical scene music and unit voice suffixes from the original image."""
import hashlib
import json
import struct
from pathlib import Path

from dxanim_lib import interpret_signals, parse_program_blocks

ROOT = Path(__file__).resolve().parents[1]
IMAGE = ROOT / "analysis/pid34888_main.exe"
DATA = ROOT / "CROSS HERMIT/CROSS HERMIT/DATA"
DEST = ROOT / "prototype/data/game_audio.json"


def catalog():
    image = IMAGE.read_bytes()
    assert hashlib.sha256(image).hexdigest() == "cae31e8db98f88833baf0f91c369c6396379407ef2f6c7f1d86bd25d26d8cb7f"

    def string(table, index):
        address, = struct.unpack_from("<I", image, table - 0x400000 + index * 4)
        start = address - 0x400000
        return image[start:image.index(0, start)].decode("ascii").upper()

    bgm = {}
    for index in range(1, 35):
        path = string(0x6B2CF4, index).replace(chr(92), "/").removeprefix("DATA/")
        if path:
            assert (DATA / path).is_file()
            bgm[index] = path
    scenes = {}
    script_ids = {int(script.stem[1:]) for script in sorted((DATA / "TACTICS/SCRIPT").glob("T[0-9][0-9][0-9][0-9].BIN"))}
    # Common-script dungeon floors and network scenarios share other scripts.
    for scene in sorted(script_ids | set(range(95))):
        start = 0x6AD1E7 - 0x400000 + scene * 42
        tracks = list(image[start:start + 3])
        assert all(track in bgm for track in tracks)
        scenes[scene] = tracks
    suffixes = [string(0x60CD04, slot) for slot in range(9)]
    for job in range(1, 13):
        for suffix in suffixes:
            assert (DATA / f"SOUND/PLW/UNITVOICE/TV{job:03}{suffix}").is_file()
    assert [image[0x21A358 + event] for event in (106, 113, 151)] == [8, 36, 6]
    entrance_ticks = {}
    # 475D60 sets direction 2 and pose 18. 465040 uses the two-stage
    # profession action table, independently of the character's voice bank.
    for job in range(1, 31):
        path_address, group = struct.unpack_from("<Ih", image, 0x210538 + job * 8)
        start = path_address - 0x400000
        archive = image[start:image.index(0, start)].decode("ascii").split(chr(92))[-1].upper()
        action_table, = struct.unpack_from("<I", image, 0x20E850 + (group + 8) * 4)
        programs, = struct.unpack_from("<I", image, 0x20F070 + (group + 8) * 4)
        direction = image[0x210510 + 2]
        index = image[action_table - 0x400000 + 18 * 16 + direction * 2]
        code, = struct.unpack_from("<H", image, programs - 0x400000 + index * 2)
        raw = (DATA / "DXANIM" / archive).read_bytes()
        motion = interpret_signals(parse_program_blocks(raw), code >> 8, code & 255)
        # First world update sets up the clip. The following AI update
        # consumes the VM terminal. Jobs 6/10 match captured update 125.
        entrance_ticks[job] = motion["root_completion_ticks"] + 2
    # Modes 0..39 and controller notifications 100..151 use two lookup bases.
    events = {event: image[(0x21A394 if event < 100 else 0x21A358) + event]
              for event in (*range(40), *range(100, 152))}
    return dict(music=bgm, scenes=scenes, unit_suffixes=suffixes,
                entrance_ticks=entrance_ticks, event_types={k: v for k, v in events.items() if v != 255})


if __name__ == "__main__":
    DEST.write_text(json.dumps(catalog(), separators=(",", ":")) + "\n", encoding="utf-8")
