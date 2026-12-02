"""Compare MAP01 visibility masks to the zero-clock Big5 objective screenshot."""
import json
from hashlib import sha256
from io import BytesIO

import numpy as np
from PIL import Image

from devtools.player_april_frames import OriginalFiles, ROOT, pixels


REFERENCE = "14-notice-inspect.png"
REFERENCE_SHA256 = "5ac3365cbd6d2b07e24eac40c666128b7485b8a76fcec5d61bdc829c8a5a9a62"
# Screen coordinates, exclusive right/bottom. Leave out portraits and fixed
# foreground regions of the notice, units and cursor. Sample only ground with
# an original atlas RGB maximum above 15; absolute black is then observable.
EXCLUDED = [(0, 30, 55, 216), (240, 350, 800, 420), (250, 174, 740, 267),
            (270, 427, 750, 500), (475, 310, 555, 380)]


def cells(observers, masks):
    visible = np.zeros((96, 64), dtype=bool)
    for x, y, reach in observers:
        width = 2 * reach + 1
        mask = np.frombuffer(bytes.fromhex(masks[str(reach)]), dtype=np.uint8).reshape(width, width)
        ys, xs = np.nonzero(mask)
        xs += x - reach
        ys += y - reach
        inside = (xs >= 0) & (xs < 64) & (ys >= 0) & (ys < 96)
        visible[ys[inside], xs[inside]] = True
    return visible


def compare():
    originals = OriginalFiles()
    reference = originals.get(REFERENCE)
    assert sha256(reference).hexdigest() == REFERENCE_SHA256
    native_visible = pixels(reference)[30:600].max(axis=2) > 0
    catalog = json.loads((ROOT / "prototype/assets/school_one/catalog.json").read_bytes())
    scene = catalog["scenes"]["1"]
    atlas = (ROOT / "prototype" / scene["atlas"].removeprefix("res://")).read_bytes()
    assert sha256(atlas).hexdigest() == scene["atlas_sha256"]
    rows = map(json.loads, originals.get("inputs.jsonl").splitlines())
    notice = next(data for _, args, data in rows if args[0] == "observe-battle"
                  and data["after"].get("camera") == [496, 15] and data["after"].get("clock") == 0)
    camera_x, camera_y = notice["after"]["camera"]
    with Image.open(BytesIO(atlas)) as image:
        region = image.crop((camera_x, camera_y, camera_x + 1024, camera_y + 570)).convert("RGB")
        samples = np.asarray(region).max(axis=2) > 15
    for left, top, right, bottom in EXCLUDED:
        samples[top-30:bottom-30, left:right] = False
    save = originals.get("prebattle.sav")
    attack_rules = catalog["attack_rules"]
    students = []
    for slot, student, side, hp, x, y in notice["active_units"]:
        if slot >= 3:
            continue
        assert side == 0 and hp > 0
        job = attack_rules["supported_roles"][str(student)]
        role = 0x7BC6AC - 0x7A50E8 + student * 0x4A0
        sense = save[role + 12 + 2 * 8]
        base = bytes.fromhex(attack_rules["jobs"][str(job)]["job_hex"])[18]
        students.append((x, y, base + sense // 10))
    gates = [(*actor["cell"], bytes.fromhex(actor["record_hex"])[0x2C])
             for actor in scene["actors"] if actor["job"] == 411]
    assert len(students) == len(gates) == 3
    prior = cells([(x, y, 14) for x, y, _ in students], scene["spells"]["masks"])
    current = cells(students + gates, scene["spells"]["masks"])
    xs = (np.arange(1024) + camera_x) // 32
    ys = (np.arange(570) + camera_y) // 16
    counts = [int(np.count_nonzero(samples & (mask[np.ix_(ys, xs)] != native_visible)))
              for mask in (prior, current)]
    result = {"reference_sha256": REFERENCE_SHA256, "camera": [camera_x, camera_y],
              "tested_pixels": int(samples.sum()), "prior_mismatches": counts[0],
              "current_mismatches": counts[1], "cell_mask_sha256": sha256(current.tobytes()).hexdigest()}
    assert (result["tested_pixels"], *counts) == (402187, 20391, 0), result
    return result


if __name__ == "__main__":
    print(json.dumps(compare(), indent=2))
