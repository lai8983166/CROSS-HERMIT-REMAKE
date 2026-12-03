"""Locate the first different response to identical HUD input on the original April save."""
import argparse
import hashlib
import io
import json
import struct
from pathlib import Path
from zipfile import ZipFile

import numpy as np
from PIL import Image

RECIPE = Path(__file__).with_name("sortie_hud_survey.json")


def read_frame(archive, frames, label, region, rect):
    with Image.open(io.BytesIO(archive.read(frames[f"{label}-{region}.png"]))) as image:
        if image.size != tuple(rect[2:]):
            raise ValueError(f"wrong dimensions at {label}/{region}: {image.size}")
        return np.array(image.convert("RGB"), dtype=np.int16)


def pixels(a, b):
    return int(np.count_nonzero(np.abs(a - b).max(axis=2) > 24))


def compare(original, remake, original_image=None, verify_glyphs=False):
    recipe = json.loads(RECIPE.read_bytes())
    image = original_image.read_bytes() if original_image else None
    if image and hashlib.sha256(image).hexdigest() != "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005":
        raise ValueError("unexpected original analysis image")
    prev_native, prev_godot = {}, {}
    rows, candidates = [], []
    with ZipFile(original) as native, ZipFile(remake) as godot:
        ref = json.loads(native.read("native.json"))
        obs = json.loads(godot.read("remake.json"))
        if (not ref["completed"] or not obs["completed"] or ref["before"] != ref["after"]
                or ref["guest_acp"] != 950 or ref["save_sha256"] != recipe["save_sha256"] or obs["save_sha256"] != ref["save_sha256"]):
            raise ValueError("survey needs both completed runs from the pinned, unmodified school save")
        frames_a, frames_b = [json.loads(z.read("frames.json")) for z in (native, godot)]
        blank = [read_frame(z, frames, "off-hover", "help", recipe["regions"]["help"])
                 for z, frames in ((native, frames_a), (godot, frames_b))]
        for label, action, x, y in recipe["steps"]:
            row = {"event": label, "input": [action, x, y], "regions": {}}
            if ref["survey"][label] != obs["survey"][label]:
                candidates.append([label, "selection", ref["survey"][label], obs["survey"][label]])
            for region, rect in recipe["regions"].items():
                a = read_frame(native, frames_a, label, region, rect)
                b = read_frame(godot, frames_b, label, region, rect)
                sample = {"different": pixels(a, b)}
                if region == "help":
                    row["native_help"] = ref["help"][label]
                    # GDI submits opaque white letter pixels. Restrict this to the
                    # text area, clear the common frame, and exclude the pointer tip.
                    masks = [np.all(im[8:74] == 255, axis=2) & ~np.all(bg[8:74] == 255, axis=2)
                             for im, bg in zip((a, b), blank)]
                    row["glyph_difference"] = int(np.count_nonzero(masks[0] != masks[1]))
                    if verify_glyphs and row["glyph_difference"]:
                        raise ValueError(f"{label}: {row['glyph_difference']} help glyph pixels differ")
                    # Comparing each panel to its own empty background isolates text.
                    row["ink"] = [[pixels(frame[top:bottom], bg[top:bottom]) for top, bottom in
                                   ((8, 26), (29, 44), (44, 58), (58, 74))]
                                  for frame, bg in zip((a, b), blank)]
                if region in prev_native:
                    changed_a = pixels(a, prev_native[region])
                    changed_b = pixels(b, prev_godot[region])
                    sample.update(original_change=changed_a, remake_change=changed_b)
                    # Rank asymmetric responses, without treating font rasterization or
                    # different animation clocks as a confirmed gameplay difference.
                    if max(changed_a, changed_b) >= 80 and max(changed_a, changed_b) > 3 * max(1, min(changed_a, changed_b)):
                        candidates.append([label, region, changed_a, changed_b])
                row["regions"][region] = sample
                prev_native[region], prev_godot[region] = a, b
            if image is not None:
                kind, index, _, mask = row["native_help"]
                expected = []
                if kind != 255:
                    offset = (0x21A4A8, 0x21A628, 0x21A778)[kind] + index * 16
                    for ptr in struct.unpack_from("<4I", image, offset):
                        start = ptr - 0x400000
                        expected.append(image[start:image.index(0, start)].decode("cp950", "replace"))
                actual = obs.get("help_text", {}).get(label)
                visible = [v > 20 for v in row["ink"][1]]
                source_lines = [kind != 255 and bool(mask & (128 >> n)) for n in range(4)]
                if actual != expected or visible != source_lines:
                    raise ValueError(f"{label}: help text or visible lines differ, original {expected}, "
                                     f"remake {actual}, visible {visible}, expected {source_lines}")
                if ref["survey"][label] != obs["survey"][label]:
                    raise ValueError(f"{label}: selection differs")
            rows.append(row)
    return {"save_sha256": recipe["save_sha256"], "events": rows, "candidates": candidates}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("remake", type=Path)
    parser.add_argument("--verify-help", type=Path, metavar="ORIGINAL_IMAGE",
                        help="verify decoded native text, visible rows, and selection at every event")
    parser.add_argument("--verify-glyphs", action="store_true", help="require pixel-identical Big5 help lettering")
    args = parser.parse_args()
    if args.verify_glyphs and not args.verify_help:
        parser.error("--verify-glyphs requires --verify-help")
    print(json.dumps(compare(args.original, args.remake, args.verify_help, args.verify_glyphs), indent=1))
