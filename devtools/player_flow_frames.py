"""Store the actual client captures as lossless deltas against the fixed April evidence."""
import json
import zlib
from io import BytesIO
from zipfile import ZIP_DEFLATED, ZipFile

import numpy as np
from PIL import Image

from devtools.player_april_frames import ORIGINAL, OriginalFiles, pixels, restore
from devtools.verify_original_player_frames import ROOT, digest

APRIL_REPORT = ROOT / "analysis/player-april-route.json"
NATIVE = {**ORIGINAL, "cold-opening": "01-cold-op", "idle-opening": "02-idle-op", "title": "02-title",
          "empty": "03-empty-list", "cancel": "04-cancel", "save-list": "11-save", "battle-opening": "14-battle"}


class Frames:
    def __init__(self, proof):
        self.proof = proof
        self.originals = OriginalFiles()
        parent = json.loads(APRIL_REPORT.read_bytes())
        path = ROOT / parent["proof_file"]
        if digest(path.read_bytes()) != parent["proof_sha256"]:
            raise ValueError("The April evidence differs from the fixed parent")
        self.april = ZipFile(path)
        self.april_index = json.loads(self.april.read("frame-index.json"))

    def base(self, reference, name):
        if reference == "april":
            return restore(self.april, name, self.april_index[name], self.originals)
        if reference == "original":
            return pixels(self.originals.get(NATIVE[name[:-4]] + ".png"))
        if reference == "narrow":
            return self.read("narrow", name)
        raise ValueError(f"Unknown frame source {reference}")

    def read(self, route, name):
        row = self.index[route][name]
        if row["base"] == "png":
            picture = pixels(self.proof.read(row["blob"]))
        else:
            picture = self.base(row["base"], name)
            if "blob" in row:
                buf = zlib.decompress(self.proof.read(row["blob"]))
                picture = picture ^ np.frombuffer(buf, dtype=np.uint8).reshape(picture.shape)
        if digest(picture.tobytes()) != row["center_rgb_sha256"]:
            raise ValueError(f"Restored pixels differ in {route}/{name}")
        return picture

    def close(self):
        self.april.close()


def client_frame(png, width):
    with Image.open(BytesIO(png)) as im:
        if im.size != (width, 768):
            raise ValueError(f"Unexpected actual client size {im.size}")
        actual = np.asarray(im.convert("RGB"))
    pad = (width - 1024) // 2
    if pad and (actual[:, :pad].any() or actual[:, -pad:].any()):
        raise ValueError("Visible content extends beyond the 4:3 image")
    return actual[:, pad:pad + 1024], digest(actual.tobytes())


def seal_native(directory, destination):
    receipt = (directory/"native.json").read_bytes()
    observations = json.loads(receipt)["observations"]
    assert len(observations)==6
    stored = set()
    with ZipFile(destination, "x", ZIP_DEFLATED) as output:
        output.writestr("native.json", receipt)
        for i,row in enumerate(observations):
            compressed = (directory/f"buttons-{i}.rgbz").read_bytes()
            raw = zlib.decompress(compressed)
            key = row["rgb_sha256"]
            assert len(raw)==16632 and digest(raw)==key
            if key not in stored:
                output.writestr(f"buttons/{key}.rgbz", compressed)
                stored.add(key)


def native_strips(archive):
    observations = json.loads(archive.read("native.json"))["observations"]
    data=[]
    for row in observations:
        key=row["rgb_sha256"]
        raw=zlib.decompress(archive.read(f"buttons/{key}.rgbz"))
        assert digest(raw)==key and len(raw)==16632
        data.append(raw)
    return data


def pack(destination, narrow, wide):
    with ZipFile(destination.parent/"native-strategies.zip") as native:
        reference_buttons = b"".join(native_strips(native))
    with ZipFile(destination, "x", ZIP_DEFLATED) as output:
        frames = Frames(output)
        frames.index = {}
        seen = set()
        try:
            for route, raw, width in [("narrow", narrow, 1024), ("wide", wide, 1360)]:
                index = frames.index[route] = {}
                with ZipFile(raw) as captured:
                    for name in sorted(captured.namelist()):
                        data = captured.read(name)
                        if name == "week1.SAV":
                            if data != frames.originals.get("prebattle.sav"):
                                raise ValueError(f"First save differs in {route}")
                            continue
                        if name == "stance-buttons.rgb" and data == reference_buttons:
                            output.writestr(route+"/stance-buttons-sha256.txt",digest(data))
                            continue
                        if not name.endswith(".png"):
                            output.writestr(route + "/" + name, data)
                            continue
                        center, full = client_frame(data, width)
                        row = {"window_rgb_sha256": full, "center_rgb_sha256": digest(center.tobytes())}
                        candidates = []
                        if route == "wide" and name in frames.index["narrow"]:
                            candidates.append("narrow")
                        if name in frames.april_index:
                            candidates.append("april")
                        if name[:-4] in NATIVE:
                            candidates.append("original")
                        encoded = BytesIO()
                        Image.fromarray(center).save(encoded, format="PNG")
                        best = encoded.getvalue()
                        base = "png"
                        for source in candidates:
                            other = frames.base(source, name)
                            delta = center ^ other
                            payload = zlib.compress(delta.tobytes(), 6) if delta.any() else b""
                            if len(payload) < len(best):
                                base, best = source, payload
                                if not best:
                                    break
                        row["base"] = base
                        if best:
                            blob = "pixels/" + digest(best)
                            row["blob"] = blob
                            if blob not in seen:
                                output.writestr(blob, best)
                                seen.add(blob)
                        index[name] = row
                output.writestr(route + "/raw-capture-sha256.txt", digest(raw.read_bytes()))
            output.writestr("frames.json", json.dumps(frames.index, sort_keys=True))
        finally:
            frames.close()
