"""Project the native board, face, workroom glossary and map geometry for April weeks 1–2."""
import hashlib
import json
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "analysis/hermit_game.exe"
GAME = ROOT / "CROSS HERMIT/CROSS HERMIT/DATA"
BASE = 0x400000


def text_sections(filename, selected=None):
    raw = (GAME / "YSTEXT" / filename).read_bytes()
    _, _, index, pool, _ = struct.unpack_from("<5I", raw)
    groups = []
    for group in range(struct.unpack_from("<I", raw, index)[0]):
        if selected is not None and group not in selected:
            groups.append([])
            continue
        first, count = struct.unpack_from("<HH", raw, index + 4 + group * 4)
        lines = []
        for number in range(first, first + count):
            start = pool + struct.unpack_from("<H", raw, pool + 4 + number * 4)[0]
            line = raw[start:raw.index(0, start)].replace(b"\x81\x40", b"\xa1\x40")
            encoding = "cp932" if line == bytes.fromhex("824f8256") else "cp950"
            lines.append(line.decode(encoding).rstrip())
        groups.append(lines)
    return groups


def map_geometry(image):
    # Original 4A0AD0 builds 26 eight-word records on its stack.
    start, end = 0x4a0af3 - BASE, 0x4a11b0 - BASE
    words = {}
    for i in range(start, end):
        if image[i:i + 3] == bytes.fromhex("66 c7 85"):
            displacement, value = struct.unpack_from("<ih", image, i + 3)
        elif image[i:i + 3] == bytes.fromhex("66 c7 45"):
            displacement, value = struct.unpack_from("<bh", image, i + 3)
        else:
            continue
        words[displacement] = value
    return [[words[-0x1a8 + 16 * row + 2 * cell] for cell in range(8)] for row in range(26)]


def export():
    image = SOURCE.read_bytes()
    assert hashlib.sha256(image).hexdigest() == "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"

    def read(address, fmt):
        return struct.unpack_from("<" + fmt, image, address - BASE)

    def name(address, encoding="ascii"):
        pointer = read(address, "I")[0] - BASE
        return image[pointer:image.index(0, pointer)].decode(encoding)

    boards = []
    pieces = []
    for slot in range(12):
        v = read(0x624520 + 38 * slot, "19h")
        boards.append(dict(layer=v[0], frame=v[1:3], body=bool(v[4]), actor=v[5:7],
                           text=v[7:9], wait=v[9:11], name=v[12:14], style=v[18],
                           fill=[v[1] + v[14], v[2] + v[15], v[16], v[17]]))
    for style in range(7):
        address = read(0x624834 + 4 * style, "I")[0]
        rows = []
        while read(address, "h")[0] != -1:
            rows.append(read(address, "6h"))
            address += 12
        pieces.append(rows)

    actors = {}
    for role in (3, 4, 7, 9, 10, 101, 127, 128, 129):
        body = 0x622250 + 8 * role
        face = 0x622668 + 60 * role
        actors[role] = dict(body=name(body).upper(), face_at=read(body + 4, "2h"),
                            portrait=name(face).upper(), portrait_target=read(face + 4, "4h"),
                            portrait_uv=read(face + 14, "2h"))
    backgrounds = {i: name(0x621bbc + 4 * i).upper() for i in (2, 6, 8, 12, 47, 118)}
    places = text_sections("MAPPOS0401.YBC")
    assert len(places) == 27
    terms_in_april = []
    index = 1
    while True:
        month, week = read(0x750a40 + 8 * index + 1, "bb")
        if month < 0:
            break
        if month == 4 and week in (1, 2):
            terms_in_april.append(index)
        index += 1
    words = text_sections("WORDS.YBC", terms_in_april)
    terms = []
    for i in terms_in_april:
        addr = 0x750a40 + 8 * i
        week = read(addr + 2, "b")[0]
        terms.append(dict(week=week, label=name(addr + 4, "cp950"), lines=words[i]))
    return dict(boards=boards, pieces=pieces, actors=actors, backgrounds=backgrounds,
                places=places, map_geometry=map_geometry(image), terms=terms)


if __name__ == "__main__":
    data = json.dumps(export(), ensure_ascii=False, separators=(",", ":")) + "\n"
    (ROOT / "prototype/data/player_adv_layout.json").write_text(data, encoding="utf8", newline="\n")
