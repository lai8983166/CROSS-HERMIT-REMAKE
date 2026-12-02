"""Compare battle display names and selected-unit animation with the original inputs."""
import hashlib
import io
import json
import struct
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image

from tools import dxanim_lib as dx

ROOT = Path(__file__).resolve().parents[1]
ORIGINAL = ROOT / "analysis/hermit_game.exe"
EFFECT = ROOT / "CROSS HERMIT/CROSS HERMIT/DATA/DXANIM/EFCT.BIN"
CAPTURES = ROOT / ".venv-audit/native-worker/map01-gestures-20261202/native.zip"


def check_names():
    raw = ORIGINAL.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
    names = json.loads((ROOT / "prototype/data/school_battle_display_names.json").read_bytes())
    for key, address, count in (("characters", 0x6162AC, 512), ("jobs", 0x616AAC, 512),
                                ("conditions", 0x617AAC, 256)):
        reference = []
        for pointer in struct.unpack_from(f"<{count}I", raw, address-0x400000):
            at = pointer-0x400000
            reference.append(raw[at:raw.index(0, at)].decode("cp950").strip())
        assert names[key] == reference, key


def source_frames():
    raw = EFFECT.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == "9c0a8896610e8168f324bc0ca91bc7e860024a8e54cf713db8ad33c2f8906106"
    sections = dx.parse_dxanim(raw)
    _, count, offsets = dx.parse_container(raw, sections[6])
    rectangles = dx.parse_block5_rects(raw, sections[5], count)
    program = dx.interpret_animation(raw, 1, 0x41)
    assert program["loop_from"] == 0 and len(program["steps"]) == 8
    frames = []
    for index, step in enumerate(program["steps"], 632):
        layer, = step["layers"]
        assert step["duration_ticks"] == 5 and layer["frame"] == index
        assert (layer["x"], layer["y"], layer["flip_x"], layer["flip_y"]) == (0, -55, False, False)
        bmp = raw[sections[6]+offsets[index]:sections[6]+offsets[index+1]]
        with Image.open(io.BytesIO(bmp)) as image:
            opaque = np.array(image) != 0
            colors = np.array(image.convert("RGB")) >> 3
        cw, ch, x, y = rectangles[index]
        frames.append((colors, opaque, x-cw//2, y-ch//2-55))
    return frames


def check_original_crops(frames):
    exact, unmatched = set(), []
    with zipfile.ZipFile(CAPTURES) as archive:
        for name in sorted(archive.namelist()):
            if not name.startswith("direction-") or not name.endswith(".png"):
                continue
            with Image.open(archive.open(name)) as crop:
                sample = np.array(crop.convert("RGB")) >> 3
            # 110 x 110 crops are centered on the source hit center, 26 px above the feet.
            best = (0.0, 0, 0, -1)
            for index, (colors, opaque, x, y) in enumerate(frames):
                height, width = opaque.shape
                for top in range(80+y, 83+y):
                    skip = max(0, -top)
                    mask = opaque[skip:]
                    for left in range(54+x, 57+x):
                        region = sample[top+skip:top+height, left:left+width][mask]
                        hits = int(np.all(region == colors[skip:][mask], axis=1).sum())
                        total = int(mask.sum())
                        best = max(best, (hits/total, hits, total, index))
            if best[0] == 1:
                exact.add((name, best[3]))
            else:
                unmatched.append((name, best[1], best[2]))
    assert len(exact) == 22 and {i for _, i in exact} == set(range(8))
    assert unmatched == [("direction-0-3.png", 130, 209)], unmatched
    print("1,280 original labels, EFCT 1:41, all eight phases in 22 complete RGB555 matches; "
          "direction-0-3.png matches 130/209 visible foreground pixels.")


if __name__ == "__main__":
    check_names()
    check_original_crops(source_frames())
