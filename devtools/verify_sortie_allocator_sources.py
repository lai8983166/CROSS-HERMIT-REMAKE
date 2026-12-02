"""Check every direct allocator call and counter displacement in the original executable sections."""
import hashlib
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


def main():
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
    print("8 direct callers, 6 signed 16-bit counter accesses, all original bytes matched.")


if __name__ == "__main__":
    main()
