"""Export the first displayed line of each purchasable skill's original help section."""
import hashlib
import json
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "prototype/data/school_purchase_names.json"


def titles():
    script = ROOT / "CROSS HERMIT/CROSS HERMIT/DATA/YSTEXT/BIG5/SKILLEXP.YBC"
    raw = script.read_bytes()
    legacy = json.loads((ROOT / "prototype/data/school_personal_skills.json").read_bytes())
    if hashlib.sha256(raw).hexdigest() != legacy["text_sha256"]:
        raise ValueError("source skill help changed")
    _, pc, end, pool, _ = struct.unpack_from("<5I", raw)
    first_line = True
    sections = []
    while pc < end:
        opcode, size = struct.unpack_from("<HH",raw,pc)
        if opcode == 17 and first_line:
            index, = struct.unpack_from("<H",raw,pc+4)
            at = pool + (struct.unpack_from("<I",raw,pool+4+4*index)[0] & 0xfffff)
            sections.append(raw[at:raw.index(0,at)])
        first_line = opcode == 18
        pc += size
    names = [s.decode("cp950").partition("（")[0] for s in sections[1:]]
    if len(names) != 84 or any(names[int(k)-1] != v for k,v in legacy["names"].items()):
        raise ValueError("skill help section mapping differs")
    return names


if __name__ == "__main__":
    OUTPUT.write_text(json.dumps(titles(),ensure_ascii=False)+"\n",encoding="utf8",newline="\n")
