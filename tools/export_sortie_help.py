"""Export the battle help rectangles and four-line Big5 records used by 49C9B0."""
import hashlib
import json
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "analysis/hermit_game.exe"
OUTPUT = ROOT / "prototype/data/sortie_help.json"
BASE = 0x400000
SHA = "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"


def export():
    image = SOURCE.read_bytes()
    if hashlib.sha256(image).hexdigest() != SHA:
        raise ValueError("unexpected original image")

    def record(table, index):
        lines = []
        for ptr in struct.unpack_from("<4I", image, table - BASE + 16 * index):
            start = ptr - BASE
            raw = image[start:image.index(0, start)]
            # Skill 63 in the original battle table ends in an orphan lead byte.
            # Decode the remaining bytes as Windows CP950 does.
            if start == 0x19F2C0:
                lines.append(raw.decode("cp950", errors="replace"))
            else:
                lines.append(raw.decode("cp950"))
        return lines

    stats = [{"rect": list(struct.unpack_from("<4h", image, 0x61AEA8 - BASE + 8 * i)),
              "lines": record(0x61A4A8, i)} for i in range(24)]
    controls = [list(struct.unpack_from("<2i", image, 0x61ADB8 - BASE + 8 * i)) for i in range(20)]
    return {"stats": stats, "controls": controls,
            "commands": [record(0x61A628, i) for i in range(21)],
            "skills": [record(0x61A778, i) for i in range(85)]}


if __name__ == "__main__":
    OUTPUT.write_text(json.dumps(export(), ensure_ascii=False, separators=(",", ":")) + "\n",
                      encoding="utf8", newline="\n")
