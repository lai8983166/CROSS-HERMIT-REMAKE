"""Compare production GPU frames with clock-bracketed native game captures."""
import argparse
import hashlib
import io
import json
from pathlib import Path
from zipfile import ZipFile

import numpy as np
from PIL import Image


def compare(media, archive, manifests):
    rows = []
    with ZipFile(archive) as frames:
        members = {Path(name).name: name for name in frames.namelist()}
        for manifest in manifests:
            source = json.loads(manifest.read_text(encoding="utf-8-sig"))
            movie = source["movie"]
            for sample in source["samples"]:
                local = media / sample["file"].removeprefix("m6-")
                original = Image.open(local).convert("RGB").resize((256, 192), Image.Resampling.LANCZOS)
                rgb = np.asarray(original, dtype=np.int16)
                scores = []
                for tick in range(sample["before"] - 2, sample["after"] + 1):
                    name = f"{movie}-{tick:05d}.png"
                    if name in members:
                        data = frames.read(members[name])
                        image = Image.open(io.BytesIO(data)).convert("RGB")
                        delta = np.abs(np.asarray(image, dtype=np.int16) - rgb)
                        scores.append((float(delta.mean()), tick, float(np.sqrt(np.mean(delta.astype(float)**2))), hashlib.sha256(data).hexdigest()))
                if not scores:
                    raise ValueError(f"No GPU frame in observed interval for {local}")
                mae, tick, rmse, digest = min(scores)
                rows.append(dict(movie=movie, original=local.name, native_ticks=[sample["before"], sample["after"]],
                                 compared_ticks=len(scores), gpu_tick=tick, mean_absolute_error=round(mae, 4),
                                 root_mean_square_error=round(rmse, 4), native_rgb_std=round(float(rgb.std()), 3),
                                 native_sha256=hashlib.sha256(local.read_bytes()).hexdigest(), gpu_sha256=digest))
    return rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("media", type=Path)
    parser.add_argument("archive", type=Path)
    parser.add_argument("manifests", nargs="+", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    result = compare(args.media, args.archive, args.manifests)
    args.output.write_text(json.dumps({"size": [256, 192], "channel_range": [0, 255],
                                       "samples": result}, indent=2) + "\n", encoding="utf-8")
