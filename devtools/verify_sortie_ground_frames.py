"""Recalculate the original EFCT 1:58 bitmap sequence and its MAP01 click samples."""
import hashlib
import io
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image

from tools import dxanim_lib as dx

ROOT = Path(__file__).resolve().parents[1]
EFFECT = ROOT / "CROSS HERMIT/CROSS HERMIT/DATA/DXANIM/EFCT.BIN"
CAPTURE = ROOT / ".venv-audit/native-worker/shared-sortie-20261202/original4.zip"


def source_frames():
    raw = EFFECT.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == "9c0a8896610e8168f324bc0ca91bc7e860024a8e54cf713db8ad33c2f8906106"
    sections = dx.parse_dxanim(raw)
    _, count, offsets = dx.parse_container(raw, sections[6])
    rects = dx.parse_block5_rects(raw, sections[5], count)
    program = dx.interpret_animation(raw, 1, 0x58)
    assert program["loop_from"] is None and program["root_completion_ticks"] == program["duration_ticks"] == 36
    steps = program["steps"]
    assert [s["duration_ticks"] for s in steps] == [6] * 6 and steps[-1]["layers"] == []
    frames = {}
    for i, step in enumerate(steps[:-1]):
        layer, = step["layers"]
        index = layer["frame"]
        assert (layer["descriptor"], index, layer["x"], layer["y"], layer["flip_x"], layer["flip_y"]) == (
            1862+i, 1522+i, -4, -12, False, False)
        bmp = raw[sections[6]+offsets[index]:sections[6]+offsets[index+1]]
        with Image.open(io.BytesIO(bmp)) as image:
            opaque = np.asarray(image) != 0
            colors = np.asarray(image.convert("RGB")) >> 3
        cw, ch, x, y = rects[index]
        frames[index] = (x-cw//2+layer["x"], y-ch//2+layer["y"], opaque, colors)
    return frames


def read_crop(archive, name):
    with archive.open(name) as stream, Image.open(stream) as image:
        assert image.size == (96, 96)
        return np.asarray(image.convert("RGB")) >> 3


def matches_at_center(sample, changed, frame):
    dx_, dy, opaque, colors = frame
    x, y = 48+dx_, 48+dy
    h, w = opaque.shape
    local_change = changed[y:y+h, x:x+w]
    same_color = (sample[y:y+h, x:x+w] == colors).all(axis=2)
    return np.count_nonzero(local_change & opaque & same_color) == np.count_nonzero(changed)


def main():
    frames = source_frames()
    assert hashlib.sha256(CAPTURE.read_bytes()).hexdigest() == "f11c775983c57c871872a58f4996680f231dfd50a46e1bfb2e05f50bce526039"
    expected = [(1522, 241), (1523, 291), (1523, 291), (1524, 328), (1525, 226)]
    with zipfile.ZipFile(CAPTURE) as archive:
        before = read_crop(archive, "guard-before.png")
        for i, (index, pixels) in enumerate(expected):
            sample = read_crop(archive, f"guard-{i}.png")
            changed = (before != sample).any(axis=2)
            assert np.count_nonzero(changed) == pixels
            assert [idx for idx, frame in frames.items() if matches_at_center(sample, changed, frame)] == [index]
    print("EFCT 1:58, five original bitmaps and six blank clocks. All five native RGB555 crop differences match.")


if __name__ == "__main__":
    main()
