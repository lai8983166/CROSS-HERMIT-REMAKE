"""Compare complete 50×57 roster cells in native and Godot guest captures."""
import io
import json
import sys
from zipfile import ZipFile

import numpy as np
from PIL import Image


def crop(archive, name):
    image = Image.open(io.BytesIO(archive.read(name + ".png"))).convert("RGB")
    assert image.size == (100, 171)
    return np.asarray(image, dtype=np.int16)[:, :50].reshape(3, 57, 50, 3)


def verify(original, remake):
    with ZipFile(original) as native, ZipFile(remake) as window:
        report = json.loads(native.read("report.json"))
        assert report["completed"] and report["before"] == report["after"]
        for name, selected in (("idle", [0, 0, 0]), ("selected", [1, 0, 0]), ("group", [1, 1, 1])):
            assert report[name] == selected
            diff = abs(crop(native, name) - crop(window, name))
            bad = np.argwhere(diff.max(axis=3) > 1)
            print(name, "max", diff.max(), "different", len(bad))
            if len(bad):
                raise ValueError(f"{name} first mismatch (slot, y, x) {bad[0]}")
        # Synthetic state inputs in the window exercise both red variants.
        idle = crop(window, "idle")
        inactive = crop(window, "inactive")
        for slot, shift in enumerate((0, 128)):
            expected = idle[slot, :30].copy()
            expected[:, :, 0] = np.maximum(0, expected[:, :, 0] - shift)
            expected[:, :, 1:] = 0
            assert abs(inactive[slot, :30] - expected).max() <= 1


if __name__ == "__main__":
    verify(*sys.argv[1:])
