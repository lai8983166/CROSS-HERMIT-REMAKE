"""Check every direct allocator call and counter displacement in the original executable sections."""
import argparse
import hashlib
import json
import zipfile
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
EXE = ROOT / "analysis/hermit_game.exe"
CALLS = {
    0x470A27: "e834ccfcff", 0x47FE2D: "e82ed8fbff", 0x47FFE4: "e877d6fbff",
    0x48093E: "e81dcdfbff", 0x48120C: "e84fc4fbff", 0x481E26: "e835b8fbff",
    0x49A3BC: "e89f32faff", 0x49A551: "e80a31faff",
}
COUNTER = {
    0x43A22C: "66c781c46302000000", 0x43D780: "668b91c4630200", 0x43D78E: "668990c4630200",
    0x43D798: "0fbf81c4630200", 0x43D7A9: "668990c4630200", 0x43D7C5: "0fbf82c4630200",
}


def sections(raw):
    pe, = struct.unpack_from("<I", raw, 0x3c)
    assert raw[pe:pe+4] == b"PE\x00\x00"
    count, = struct.unpack_from("<H", raw, pe+6)
    opt_size, = struct.unpack_from("<H", raw, pe+20)
    image_base, = struct.unpack_from("<I", raw, pe+24+28)
    for i in range(count):
        entry = pe+24+opt_size+40*i
        flags, = struct.unpack_from("<I", raw, entry+36)
        if flags & 0x20000000:
            rva, size, offset = struct.unpack_from("<III", raw, entry+12)
            yield image_base+rva, raw[offset:offset+size]


def source_patrol_table(raw):
    """4750B0 indexes the 84-byte actor template by 249 minus the live slot."""
    catalog = json.loads((ROOT / "prototype/assets/school_one/catalog.json").read_bytes())["scenes"]["1"]
    template_table, = struct.unpack_from("<I", raw, 0x2a7f6c+4)
    rows = {}
    for actor in catalog["actors"]:
        if actor["state"] != 1 or bytes.fromhex(actor["record_hex"])[0xa4] != 5:
            continue
        slot = actor["work_index"]
        start = template_table-0x400000+(249-slot)*84
        template = raw[start:start+84]
        assert struct.unpack_from("<H", template)[0] == actor["character_id"]
        rows[str(slot)] = template[0x14:0x54].hex()
    return {"image_sha256": hashlib.sha256(raw).hexdigest(), "template_table": hex(template_table), "work_ai": rows}


def check_routes(raw):
    for route, size in ((2, 3), (3, 3), (4, 5), (5, 5)):
        count, addr = struct.unpack_from("<B3xI", raw, 0x2a8a80+8*route)
        assert count == size
        items = [struct.unpack_from("<BB2xib3x", raw, addr-0x400000+i*12) for i in range(count)]
        assert all(flags == 0 for x, y, wait, flags in items)
        if route in (4, 5):
            assert items[-1] == (31, 45, 0, 0)
    assert raw[0x7f127:0x7f12b].hex() == "c6411900"


def check_idle_reference(raw, table):
    path = ROOT / ".venv-audit/native-worker/shared-sortie-20261202/nativeRallyIdle2.zip"
    with zipfile.ZipFile(path) as archive:
        report = json.loads(archive.read("native.json"))["rally"]
    zero_clock, snapshot = report["ai_start"][0]
    assert zero_clock == 0 and len(snapshot) == len(table["work_ai"]) == 16
    for slot, route, work_hex, foot in snapshot:
        data = bytes.fromhex(work_hex)
        expected = bytes.fromhex(table["work_ai"][str(slot)])
        assert data[0x1c:0x1c+40] == expected[:40]
    waiting = sorted([int(k) for k in table["work_ai"]] + [244, 245, 246])
    released = {}
    state = 0x87654321
    for clock in range(2, 81):
        for slot in waiting.copy():
            roll = (state >> 16) & 32767
            state = (state*0x48d159e1+1) & 0xffffffff
            if clock-1 > 30+20*(roll % 10):
                waiting.remove(slot)
                released[slot] = clock
    for slot in map(int, table["work_ai"]):
        actual = next(row[0] for row in report["patrol"] if row[1] == slot and row[4:6] == [2, 3])
        assert released[slot] == actual

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write-ai", type=Path, help="Write the reconstructed MAP01 AI table here")
    args = parser.parse_args()
    raw = EXE.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
    calls, accesses = {}, {}
    disp = struct.pack("<I", 0x263c4)
    for base, code in sections(raw):
        for i, op in enumerate(code[:-4]):
            if op == 0xe8 and base+i+5+struct.unpack_from("<i", code, i+1)[0] == 0x43d660:
                calls[base+i] = code[i:i+5].hex()
            if code.startswith(disp, i):
                addr = base+i-3
                assert addr in COUNTER, hex(addr)
                accesses[addr] = code[i-3:i-3+len(bytes.fromhex(COUNTER[addr]))].hex()
    assert calls == CALLS and accesses == COUNTER
    table = source_patrol_table(raw)
    expected = (json.dumps(table, indent=2)+chr(10)).encode()
    assert expected.decode() == (ROOT / "prototype/data/school_map01_patrol_ai.json").read_text(encoding="utf8")
    if args.write_ai:
        args.write_ai.write_bytes(expected)
    check_routes(raw)
    check_idle_reference(raw, table)
    print("16 original MAP01 AI templates and all 16 idle releases matched.")
    print("8 direct callers, 6 signed 16-bit counter accesses, all original bytes matched.")


if __name__ == "__main__":
    main()
