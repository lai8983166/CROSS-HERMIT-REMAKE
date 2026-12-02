"""Project the first two mission descriptions and the starting roster's MVP scripts."""
import json
import re
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "analysis/ybc_disasm"
sys.path.insert(0, str(ROOT))
from tools.dxanim_lib import interpret_animation


def read(name):
    return (SCRIPTS / f"{name}.YBC.txt").read_text("utf8").splitlines()


def project():
    data = ROOT / "CROSS HERMIT/CROSS HERMIT/DATA"
    raw = (data / "YSTEXT/TACTICSEXP.YBC").read_bytes()
    _, _, groups, pool, _ = struct.unpack_from("<5I", raw)
    sections = []
    for i in range(1, 9):
        first, count = struct.unpack_from("<2H", raw, groups + 4 + i * 4)
        lines = []
        for number in range(first, first + count):
            offset = pool + struct.unpack_from("<H", raw, pool + 4 + number * 4)[0]
            line = raw[offset:raw.index(0, offset)].replace(bytes.fromhex("8140"), bytes.fromhex("a140"))
            lines.append(line.decode("cp950"))
        sections.append(lines)

    mood = interpret_animation((data / "MENU/ANMHAN.BIN").read_bytes(), 0, 3)
    poses = []
    for step in mood["steps"]:
        front, glow = step["layers"]
        assert (front["x"], front["y"], glow["x"], glow["y"], glow["palette"]) == (0, -20, 0, -20, 204)
        poses.append([step["duration_ticks"], front["frame"], glow["frame"]])
    awards = {}
    for role in (3, 4, 9):
        pages = []
        branch = None
        clear = True
        for line in read(f"MVP{role:03}"):
            if "TEXTACTIVE" in line and "L_" in line:
                branch = []
                pages.append(branch)
                clear = True
            elif branch is not None:
                if "11 GOTO" in line:
                    branch = None
                elif "44 TEXTCLEAR" in line:
                    clear = True
                elif cue := re.search(r'65 BGM\s+adv=8\s+v0x([a-f0-9]+)', line):
                    voice = int(cue[1], 16)
                elif text := re.search(r'17 TEXT\s+adv=6\s+#\d+ "(.*)"$', line):
                    branch.append([text[1], voice, clear])
                    clear = False
        awards[str(role)] = pages
    return {"missions": [sections[:4], sections[4:]], "mvp": awards, "class_animation": poses}


if __name__ == "__main__":
    target = ROOT / "prototype/data/player_april_text.json"
    target.write_text(json.dumps(project(), ensure_ascii=False, separators=(",", ":")) + "\n", "utf8")
