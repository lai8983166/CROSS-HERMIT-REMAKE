"""Extract the MAP02 ordinary guard search settings from the pinned game image."""
import argparse
import hashlib
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
IMAGE_SHA = "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
CATALOG = ROOT / "prototype/assets/school_two/catalog.json"
OUTPUT = ROOT / "prototype/data/school_map02_guard_search.json"


def extract(image):
    if hashlib.sha256(image).hexdigest() != IMAGE_SHA:
        raise ValueError("Unexpected game image")
    table = struct.unpack_from("<I", image, 0x2A7F6C + 2 * 4)[0]
    records = json.loads(CATALOG.read_bytes())["scenes"]["2"]["actors"]
    profiles = []
    slots = []
    roam = {}
    for index, actor in enumerate(records):
        if actor["work_index"] != 249 - index:
            raise ValueError("Unexpected MAP02 slot order")
        ai = table - 0x400000 + index * 0x54 + 0x14
        mode, walk, rest = struct.unpack_from("<iii", image, ai)
        if mode == 2:
            roam[str(actor["work_index"])] = [walk, rest]
        # 4750B0/4DA710 copy the template to work+2AC. Keep the source
        # bytes from the scan interval through the base acquisition flag.
        profile = image[ai + 0x0C:ai + 0x1D].hex()
        if profile not in profiles:
            profiles.append(profile)
        slots.append(profiles.index(profile))
    return {"table": hex(table), "first_slot": 249, "profiles": profiles, "slots": slots,
            "roam": roam}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--image", type=Path, default=ROOT / "analysis/hermit_game.exe")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = (json.dumps(extract(args.image.read_bytes()), separators=(",", ":")) + "\n").encode()
    if args.check:
        if OUTPUT.read_text().encode() != data:
            raise ValueError("MAP02 search settings differ from the source image")
    else:
        OUTPUT.write_bytes(data)
    print(hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
