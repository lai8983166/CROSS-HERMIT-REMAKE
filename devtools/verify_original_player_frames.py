"""Verify RGB frame comparisons. Identical frames reuse the native image; others retain a lossless XOR."""
import argparse
import hashlib
import json
from pathlib import Path
import zlib

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PARENT = ROOT / "analysis/original-new-game-baseline.json"
REPORT = ROOT / "analysis/original-player-entry.json"
EVIDENCE = ROOT / ".venv-audit/native-worker/player-entry-20261202"
NAMES = {"title": "02-title", "empty": "03-empty-list", "cancel": "04-cancel",
         "chapter": "05-chapter", "first": "06-first-text", "option": None, "multi": None, "multi-next": None}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def rgb(path):
    with Image.open(path) as image:
        if image.size != (1024, 768):
            raise ValueError(f"Unexpected render dimensions at {path}")
        return np.asarray(image.convert("RGB"))


def compare(captures=None):
    parent = json.loads(PARENT.read_bytes())
    parent_files = {row["name"]: row["sha256"] for row in parent["files"]}
    folder = EVIDENCE / "pixels"
    sealed = {} if captures else json.loads(REPORT.read_bytes())["frames"]
    if captures:
        folder.mkdir(exist_ok=False)
    rows = {}
    for key, name in NAMES.items():
        if name:
            native = ROOT / parent["local_directory"] / (name + ".png")
            if digest(native.read_bytes()) != parent_files[native.name]:
                raise ValueError(f"Original baseline mismatch for {native.name}")
        else:
            native = EVIDENCE / (key + ".png")
        reference = rgb(native)
        patch_id = sealed.get(key, {}).get("xor_sha256")
        if captures:
            actual = rgb(captures / (key + ".png"))
            xor = reference ^ actual
            if np.any(xor):
                data = zlib.compress(xor.tobytes(), 9)
                patch_id = digest(data)
                patch = folder / (patch_id + ".zlib")
                if not patch.exists():
                    patch.write_bytes(data)
        elif patch_id:
            data = (folder / (patch_id + ".zlib")).read_bytes()
            if digest(data) != patch_id:
                raise ValueError(f"Corrupt delta for {key}")
            xor = np.frombuffer(zlib.decompress(data), np.uint8).reshape(reference.shape)
            actual = reference ^ xor
        else:
            actual = reference
        delta = np.abs(actual.astype(np.int16) - reference)
        ys, xs = np.where(delta.any(axis=2))
        row = {"original_file": native.relative_to(ROOT).as_posix(), "original_sha256": digest(native.read_bytes()),
               "remake_rgb_sha256": digest(actual.tobytes()), "different_pixels": int(xs.size),
               "max_channel_difference": int(delta.max())}
        if xs.size:
            row["bounds_inclusive"] = [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]
            row["xor_sha256"] = patch_id
        rows[key] = row
    extra = {}
    for name in ["occupied.png", "qualification.json", "godot-guest.txt", "godot-headless.txt","guest-storage.json"]:
        path = EVIDENCE / name
        extra[name] = {"bytes": path.stat().st_size, "sha256": digest(path.read_bytes())}
    return {"dimensions": [1024, 768], "baseline_lf_sha256": digest(PARENT.read_bytes().replace(b"\r\n", b"\n")), "frames": rows, "objects": extra}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seal-new-captures", type=Path, help="first sealing of a new pixel-delta directory")
    args = parser.parse_args()
    result = compare(args.seal_new_captures)
    if args.seal_new_captures:
        REPORT.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    elif result != json.loads(REPORT.read_bytes()):
        raise SystemExit("Frame verification failed")
    for name, row in result["frames"].items():
        print(f"{name}: {row['different_pixels']} different pixels")
