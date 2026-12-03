"""Replay original march captures independently and rank the first differing updates."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def compare(godot, save, archive, scratch):
    with tempfile.TemporaryDirectory(dir=scratch) as folder:
        env = dict(os.environ, APPDATA=folder, LOCALAPPDATA=folder, TEMP=folder, TMP=folder)
        proc = subprocess.run([godot, "--headless", "--path", ROOT / "prototype", "--script",
                               Path(__file__).with_name("compare_map02_exchange.gd").resolve(),
                               "--", save, archive], env=env, capture_output=True, text=True,
                              encoding="utf8", errors="replace", timeout=300)
        rows = [json.loads(line) for line in proc.stdout.splitlines() if line.startswith("{")]
        if proc.returncode or len(rows) != 1 or "ERROR:" in proc.stderr or not rows[0]["compared"]:
            raise RuntimeError(f"{archive.name} comparison failed {proc.stderr[-1200:]}")
        result = rows[0]
        result["archive"] = archive.name
        digest = hashlib.sha256()
        with archive.open("rb") as stream:
            for block in iter(lambda: stream.read(65536), b""):
                digest.update(block)
        result["sha256"] = digest.hexdigest()
        pairs = [(v["adjacent"][0]["simulation"], k) for k, v in result["first"].items()
                 if "adjacent" in v]
        result["adjacent_order"] = sorted(pairs)
        return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("save", type=Path)
    parser.add_argument("archives", nargs="+", type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    if args.output.exists():
        parser.error("Choose a fresh report path")
    results = []
    for archive in args.archives:
        row = compare(args.godot.resolve(strict=True), args.save.resolve(strict=True),
                      archive.resolve(strict=True), args.output.resolve().parent)
        print(archive.name, row["compared"], "samples,", len(row["first"]), "differing fields,",
              "first adjacent differences", row["adjacent_order"][:4], flush=True)
        results.append(row)
    with args.output.open("x", encoding="utf8") as stream:
        json.dump(results, stream, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()
