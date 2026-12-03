"""Compare the actual MAP01 portrait strip with both rendered Godot fields."""
import io
import json
import sys
from zipfile import ZipFile

import numpy as np
from PIL import Image


def strip(archive, name):
    image = Image.open(io.BytesIO(archive.read(name + ".png"))).convert("RGB")
    assert image.size == (50, 9)
    return np.asarray(image)


def width(image):
    return int(np.all(image[7] == [0, 255, 255], axis=1).sum())


def compare(original, remake):
    with ZipFile(original) as native, ZipFile(remake) as window:
        report = json.loads(native.read("native.json"))
        assert report["completed"] and report["before"] == report["after"]
        cast = report["rally"]
        start = next(row[0] for row in cast["changes"] if row[1:3] == [6, 21])
        frames = {t-start: strip(native, str(t)) for t, *_ in cast["frames"]}
        assert max(map(width, frames.values())) == 48
        for tick in (10, 30, 80, 138, 150, 168):
            first = strip(window, f"1-{tick}")
            second = strip(window, f"2-{tick}")
            assert np.array_equal(first[7], second[7]), tick
            if tick in frames:
                assert np.array_equal(first, frames[tick]), tick
                print(tick, width(first), "exact strip")
                continue
            # Never count a skipped native clock as an exact match.
            neighbours = [frames[tick-1], frames[tick+1]]
            limits = sorted(map(width, neighbours))
            assert limits[0] <= width(first) <= limits[1] and limits[1]-limits[0] <= 2
            assert all(np.array_equal(np.delete(first, 7, 0), np.delete(row, 7, 0))
                       for row in neighbours)
            print(tick, width(first), "bracketed by adjacent native frames", limits)


if __name__ == "__main__":
    compare(*sys.argv[1:])
