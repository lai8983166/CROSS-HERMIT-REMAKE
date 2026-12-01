"""Check the Godot winter story against the original CHAPTER310/079 instruction streams."""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "CROSS HERMIT/CROSS HERMIT/DATA/ADV/DAT"
SAVE_SHA = "9de62e1610e6b14ccaaf89385945fe7c9af32decd4f130bfe118be87ddb4c8cc"


def execute(chapter, choices):
    raw = (DATA / f"CHAPTER{chapter}.YBC").read_bytes()
    _, base, end, pool, _ = struct.unpack_from("<5I", raw)
    def text(index):
        offset, = struct.unpack_from("<H", raw, pool + 4 + index * 4)
        start = pool + offset
        return raw[start:raw.index(0, start)].replace(bytes.fromhex("8140"), bytes.fromhex("a140")).decode("cp950")
    offset = base
    selected = []
    lines = []
    effects = []
    menus = []
    visited = set()
    while offset < end:
        if offset in visited:
            raise ValueError("unexpected cycle")
        visited.add(offset)
        op, size = struct.unpack_from("<HH", raw, offset)
        payload = offset + 4
        offset += size
        if op == 17:
            index, = struct.unpack_from("<H", raw, payload)
            lines.append([index, text(index)])
        elif op == 61:
            register, count = struct.unpack_from("<II", raw, payload)
            assert register == 0
            menus.append([text(i) for i in struct.unpack_from(f"<{count}I", raw, payload+8)])
            selected.append(choices[len(selected)])
            assert 0 <= selected[-1] < count
        elif op == 8:
            comparison, register, value, target = struct.unpack_from("<4I", raw, payload)
            assert (comparison, register, value >> 28) == (1, 0, 2)
            if selected[-1] == value & 0x0fffffff:
                offset = base + target
        elif op == 11:
            offset = base + struct.unpack_from("<I", raw, payload)[0]
        elif op in (144, 151, 91):
            operands = struct.unpack_from("<I" if op == 144 else "<II", raw, payload)
            assert all(v >> 28 == 2 for v in operands)
            effects.append([op, *[v & 0x0fffffff for v in operands]])
        elif op == 19:
            assert list(choices) == selected
            return {"choices": selected, "menus": menus, "lines": lines, "effects": effects}
    raise ValueError("chapter did not reach END")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("save", type=Path)
    args = parser.parse_args()
    if hashlib.sha256(args.save.read_bytes()).hexdigest() != SAVE_SHA:
        parser.error("expected the original December week 3 school checkpoint")
    routes = [execute("310", choices) for choices in ([0], [1, 0], [1, 1], [1, 2])]
    worker = ROOT / ".venv-audit/native-worker"
    with tempfile.TemporaryDirectory(dir=worker) as directory:
        oracle = Path(directory) / "expected.json"
        oracle.write_text(json.dumps({"routes": routes, "arrival": execute("079", [])}), encoding="utf8")
        subprocess.run([args.godot.resolve(), "--headless", "--path", ROOT/"prototype",
                        "--log-file", Path(directory)/"godot.log", "--script", ROOT/"devtools/verify_chapter310.gd",
                        "--", args.save.resolve(), oracle], check=True)
