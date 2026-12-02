"""Losslessly retain the guest screenshots against the fixed native April baseline."""
import json
import zlib
from io import BytesIO
from zipfile import ZIP_DEFLATED, ZipFile

import numpy as np
from PIL import Image

from devtools.verify_original_player_frames import PARENT, ROOT, digest


# The two intermediary chapters and the second week's schedule confirmation
# have no equivalent native capture in the parent run.
ORIGINAL = {
    "new-card": "05-chapter", "chapter-003": "06-first-text", "first-office": "08-workroom",
    "chapter-006": "09-leave", "week1-school": "10-school", "week1-saved": "12-write",
    "confirm-sortie": "13-sortie", "objective": "14-notice-inspect", "orders": "17-orders",
    "verdict": "21-perfect", "results": "22-results", "growth": "23-growth",
    "chapter-009": "25-return-story", "returned-office": "26-return-office",
    "week2-school": "27-return-school", "week2-saved": "28-return-save", "restart-first": "13-sortie",
}


def pixels(png):
    with Image.open(BytesIO(png)) as image:
        if image.size != (1024, 768):
            raise ValueError(f"Unexpected frame size {image.size}")
        return np.asarray(image.convert("RGB"))


class OriginalFiles:
    def __init__(self):
        manifest = json.loads(PARENT.read_bytes())
        self.root = ROOT / manifest["local_directory"]
        self.hashes = {row["name"]: row["sha256"] for row in manifest["files"]}

    def get(self, name):
        data = (self.root / name).read_bytes()
        if digest(data) != self.hashes[name]:
            raise ValueError(f"Original source mismatch: {name}")
        return data


def seal(capture, destination):
    originals = OriginalFiles()
    with ZipFile(capture) as source, ZipFile(destination, "x", ZIP_DEFLATED) as output:
        index = {}
        stored = set()
        for name in source.namelist():
            data = source.read(name)
            if name == "week1.SAV":
                if data != originals.get("prebattle.sav"):
                    raise ValueError("The observed first save differs from the original")
                continue
            if not name.endswith(".png"):
                output.writestr(name, data)
                continue
            actual = pixels(data)
            row = {"rgb_sha256": digest(actual.tobytes())}
            native = ORIGINAL.get(name[:-4])
            encoding = "png"
            if native:
                row["reference"] = native + ".png"
                delta = actual ^ pixels(originals.get(row["reference"]))
                row["different_pixels"] = int(np.any(delta, axis=2).sum())
                encoded = zlib.compress(delta.tobytes(), 9)
                if len(encoded) < len(data):
                    data, encoding = encoded, "xor"
            blob = f"pixels/{digest(data)}.{encoding}"
            row["blob"] = blob
            if blob not in stored:
                output.writestr(blob, data)
                stored.add(blob)
            index[name] = row
        output.writestr("frame-index.json", json.dumps(index, sort_keys=True))
        output.writestr("capture.json", json.dumps({"bytes": capture.stat().st_size, "sha256": digest(capture.read_bytes()),
                                                    "week1_reference": "prebattle.sav"}))


def restore(archive, name, row, originals):
    blob = row["blob"]
    data = archive.read(blob)
    if blob != f"pixels/{digest(data)}.{blob.rsplit('.', 1)[1]}":
        raise ValueError(f"Damaged frame data for {name}")
    if blob.endswith(".xor"):
        reference = pixels(originals.get(row["reference"]))
        actual = reference ^ np.frombuffer(zlib.decompress(data), dtype=np.uint8).reshape(reference.shape)
    else:
        actual = pixels(data)
    if digest(actual.tobytes()) != row["rgb_sha256"]:
        raise ValueError(f"Frame reconstruction failed for {name}")
    return actual
