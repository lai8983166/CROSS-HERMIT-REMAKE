"""Export the original ADV chapters as executable rows with source file offsets."""
import hashlib
import json
import struct

from devtools.m4_chapter_inventory import CHAPTERS, inspect_chapter

ROOT = CHAPTERS.parents[5]
OUT = ROOT / "prototype/data/school_ybc_chapters.json"


def decode_line(raw, chapter, index):
    raw = raw.replace(bytes.fromhex("8140"), bytes.fromhex("a140"))
    if (chapter, index) == ("023", 157):
        raw = raw.removesuffix(bytes.fromhex("8142")) + bytes.fromhex("a143")
    if (chapter, index) == ("042", 12):
        raw = raw.replace(bytes.fromhex("91e3"), "代".encode("cp950"))
    return raw.decode("cp950")


def export():
    chapters = {}
    speakers = {}
    image = (ROOT / "analysis/hermit_game.exe").read_bytes()
    assert hashlib.sha256(image).hexdigest() == "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
    for path in sorted(CHAPTERS.glob("CHAPTER*.YBC")):
        raw = path.read_bytes()
        inspect_chapter(raw)
        name = path.stem[7:]
        _, start, end, pool, tail = struct.unpack_from("<5I", raw)
        assert start == 20 and end <= pool <= tail <= len(raw)
        resources = [raw[i:i+48].split(b"\0")[0].decode("ascii").replace(chr(92), "/")
                     for i in range(end, pool, 48)]
        texts = []
        count = struct.unpack_from("<I", raw, pool)[0] if pool < len(raw) else 0
        for i in range(count):
            offset, = struct.unpack_from("<H", raw, pool+4+i*4)
            data = raw[pool+offset:raw.index(0, pool+offset)]
            texts.append(decode_line(data, name, i))
        rows = []
        cursor = start
        while cursor < end:
            op, size = struct.unpack_from("<HH", raw, cursor)
            fmt = "<H" if op == 17 else "<"+"I"*((size-4)//4)
            values = list(struct.unpack_from(fmt, raw, cursor+4))
            if op == 17:
                assert values[0] < len(texts), (name, values, count, pool, tail, len(raw))
            elif op in (15, 172):
                target = resources[values[0]].split("/")[-1].upper()
                assert target.startswith("CHAPTER") and target.endswith(".YBC")
                values = [target[7:-4]]
            elif op == 67:
                values = [resources[values[0]]]
            elif op == 8:
                cmp, var, imm, dest = values
                assert cmp == 1 and var == 0 and imm >> 28 == 2
                values = [imm & 0xfffffff, start+dest]
            elif op == 11:
                values[0] += start
            elif op == 61:
                assert values[0] == 0 and values[1] == len(values)-2
                values = values[2:]
            elif op == 169:
                assert values[0] == 0 and values[1] >> 28 == 2
                values = [values[1] & 0xfffffff]
            elif op == 171:
                assert values == [0]
                values = []
            elif op != 65:
                assert all(v >> 28 == 2 for v in values), (name, cursor, op)
                values = [v & 0xfffffff for v in values]
            if op in (22, 26, 27, 29, 30, 33):
                role = values[2 if op == 26 else 1]
                if role != 0xfffffff and str(role) not in speakers:
                    addr, = struct.unpack_from("<I", image, 0x221f2c+role*4)
                    pos = addr-0x400000
                    speakers[str(role)] = image[pos:image.index(0,pos)].decode("cp950")
            rows.append([cursor, op, *values])
            cursor += size
        chapters[name] = {"sha256": hashlib.sha256(raw).hexdigest(), "texts": texts, "rows": rows}
    assert len(chapters) == 153
    return {"speakers": speakers, "chapters": chapters}


if __name__ == "__main__":
    OUT.write_text(json.dumps(export(), ensure_ascii=False, separators=(",", ":"))+"\n",
                   encoding="utf8", newline="\n")
