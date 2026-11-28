"""Cross-check the January navigator against the frozen original x86 reports."""
import argparse
import gzip
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def report(name, sha256):
    source = ROOT / "analysis" / name
    if hashlib.sha256(source.read_bytes()).hexdigest() != sha256:
        raise ValueError(f"source identity changed: {name}")
    with gzip.open(source, "rt", encoding="utf-8") as stream:
        return json.load(stream)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("godot", type=Path)
    args = parser.parse_args()
    paths = report("battle-pathfinding-source-v2-20261024.json.gz", "d9bc9a9071e2b1482c25bfdf7e1a1d3b49006f6cb8b23461decc6f4680a96d45")
    cases = []
    for row in paths["cases"]:
        case = row["input"]
        if case["kind"] != "search":
            continue
        mode = 0 if case["mode"] == 4 else case["mode"]
        terrain = paths["source_contract"]["terrain"]
        grid = [[int(terrain[int(cell)][mode] != 0) for cell in line] for line in case["grid"]]
        cases.append([case["name"], grid, case["occupied"] if case["avoid"] else [],
                      case["start"], case["goal"], row["waypoints"] if row["result"] == 1 else []])
    moves = report("battle-unit-movement-source-v1-20261024.json.gz", "32a42d9b89bb4a2ef1143d9c1cfaa63b578c8c38e8612d445b430a04474b97de")
    headings = []
    for row in moves["cases"][:8]:
        case = row["input"]
        first = [list(struct.unpack_from("<ii", bytes.fromhex(step["after_hex"]), 0x2EC))
                 for step in row["steps"][1:4:2]]
        headings.append([case["name"], case["path"]["start"], case["path"]["goal"], len(row["steps"]), first])
    with tempfile.TemporaryDirectory(dir=ROOT / ".venv-audit") as temp:
        payload = Path(temp) / "oracle.json"
        payload.write_text(json.dumps([cases, headings]), encoding="utf-8")
        subprocess.run([args.godot, "--headless", "--log-file", Path(temp) / "godot.log",
                        "--path", ROOT / "prototype", "--script", Path(__file__).with_suffix(".gd"),
                        "--", payload], check=True)


if __name__ == "__main__":
    main()