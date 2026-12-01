"""Export the chapter interpreter's original packed voice IDs into relocatable paths."""
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "prototype/data"


def main():
    image = (ROOT / "analysis/pid34888_main.exe").read_bytes()
    chapters = json.loads((DATA / "school_ybc_chapters.json").read_text(encoding="utf-8"))["chapters"]
    ids = {row[2] for chapter in chapters.values() for row in chapter["rows"] if row[1] == 65}

    def pointer(address):
        return struct.unpack_from("<I", image, address - 0x400000)[0]

    voices = {}
    for cue in sorted(ids):
        table = pointer(0x621988 + 4 * (cue & 0xffff))
        address = pointer(table + 4 * (cue >> 16)) - 0x400000
        path = image[address:image.index(0, address)].decode("ascii").upper().replace(chr(92), "/")
        # The original V019 first line contains a vertical tab in place of V.
        if path == "V019/" + chr(11) + "019_001_01.MP3":
            path = "V019/V019_001_01.MP3"
        if not path.endswith(".MP3") or ".." in path:
            raise ValueError((cue, path))
        voices[str(cue)] = path
    (DATA / "chapter_voice_paths.json").write_text(json.dumps(voices, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
