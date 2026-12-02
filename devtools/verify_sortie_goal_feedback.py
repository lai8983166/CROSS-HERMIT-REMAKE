"""Compare the footprint of the transient order effect at the same MAP01 destination."""
import argparse
import hashlib
import io
import json
from pathlib import Path
from zipfile import ZipFile

from PIL import Image, ImageChops
from devtools.verify_sortie_comparison import summarize


def picture(archive, name):
    with Image.open(io.BytesIO(archive.read(name))) as image:
        x, y = (image.width - 96) // 2, (image.height - 96) // 2
        return image.convert("RGB").crop((x, y, x + 96, y + 96))


def masks(archive, prefix):
    before = f"{prefix}-before.png"
    scene = picture(archive, before)
    result = []
    for name in sorted(archive.namelist()):
        if name != before and name.startswith(prefix + "-") and name.endswith(".png"):
            difference = ImageChops.difference(scene, picture(archive, name))
            result.append({index for index, pixel in enumerate(difference.getdata()) if any(pixel)})
    return result


def native_lifetimes(path, qualification):
    with ZipFile(path) as archive:
        data = json.loads(archive.read("native.json"))
    assert data["completed"] and data["qualification"] == qualification and data["before"] == data["after"]
    out = {}
    for key in ("unselected_goal_clock", "goal_clock"):
        rows = data[key]
        visible = [r for r in rows if r[1:3] == [1008, 360]]
        assert rows[0][1:3] == rows[-1][1:3] == [-1, -1]
        assert rows[-1][3:] == [36, 0, 1] and visible
        assert {r[3] for r in visible} == set(range(1, 36))
        assert rows[-1][0] - visible[0][0] == 35
        out[key] = {"first_active_clock": visible[0][0], "cleared_clock": rows[-1][0],
                    "last_age": rows[-1][3], "sampled_ages": sorted({r[3] for r in visible})}
    return out


def compare(original, before, after, early, clocks):
    comparison = summarize(original.parent, original, after, early)
    with ZipFile(original) as native, ZipFile(before) as previous, ZipFile(after) as current:
        expected = masks(native, "guard")
        baseline = masks(previous, "goal")
        observed = masks(current, "goal")
        exact = []
        for i, pixels in enumerate(expected):
            for j, shown in enumerate(observed):
                if pixels != shown or not pixels:
                    continue
                a = picture(native, f"guard-{i}.png").load()
                b = picture(current, f"goal-{j:02d}.png").load()
                if all(tuple(v >> 3 for v in a[p % 96, p // 96]) ==
                       tuple(v >> 3 for v in b[p % 96, p // 96]) for p in pixels):
                    exact.append([i, j, len(pixels)])
        assert len({entry[2] for entry in exact}) >= 2, "Two distinct original RGB555 footprints required"
        prior = json.loads(previous.read("graphical.json"))
        run = json.loads(current.read("graphical.json"))
        assert prior["qualification"] == run["qualification"] and prior["initial_save"] == comparison["save"]
        assert prior["completed"] and prior["original_after"] == run["original_before"]

    assert len(expected) == 5 and len(baseline) == len(observed) == 10
    assert not any(baseline) and all(expected)
    assert len({frozenset(mask) for mask in observed if mask}) >= 2
    assert comparison["goal_feedback"]["native_marker"] == [1008, 360]
    best = max((len(a & b) / len(a | b), i, j) for i, a in enumerate(expected)
               for j, b in enumerate(observed) if b)
    # Both independent cameras sampled the same 96x96 pixel window. No registration or resizing.
    assert best[0] > 0.5, f"No frame overlapped a majority of original and remake foreground pixels: {best}"
    return {
        "save": comparison["save"], "world_center": [1008, 360], "crop": [96, 96],
        "sources": {p.name: {"bytes": p.stat().st_size, "sha256": hashlib.sha256(p.read_bytes()).hexdigest()}
                    for p in (original, before, after, clocks)},
        "native_clock_samples": native_lifetimes(clocks, run["qualification"]), "exact_rgb555_matches": exact,
        "native_changed_pixels": list(map(len, expected)), "before_changed_pixels": list(map(len, baseline)),
        "after_changed_pixels": list(map(len, observed)), "best_unshifted_overlap": round(best[0], 6),
        "native_sample": best[1], "remake_sample": best[2],
        "sample_ms_from_mouse_down": [run["pictures"][f"goal-{i:02d}"]["ms_from_down"] for i in range(10)],
        "standard_targets": comparison["standard_targets"], "installation": comparison["installation"],
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("original", "before", "after", "early", "clocks"):
        parser.add_argument(arg, type=Path)
    print(json.dumps(compare(**vars(parser.parse_args())), indent=2))
