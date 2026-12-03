"""Compare all 612 sortie effect rows to the original mapped executable; --rows emits CSV."""
import argparse
import csv
import hashlib
import json
import struct
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "prototype/data"
STAGES = ("cast_fx", "release_fx", "sync_fx", "impact_fx")


def audit(show_rows):
    image = (ROOT / "analysis/hermit_game.exe").read_bytes()
    if hashlib.sha256(image).hexdigest() != "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005":
        raise ValueError("unexpected mapped image")
    catalog = json.loads((DATA / "sortie_light.json").read_bytes())
    visuals = json.loads((DATA / "skill_visuals.json").read_bytes())["rows"]
    if list(catalog["skills"]) != [str(i) for i in range(612)] or len(visuals) != 612:
        raise ValueError("missing or duplicate row")
    clips = catalog["clips"]
    visible = {int(key) for key, clip in clips.items() if any(step["layers"] for step in clip["steps"])}
    stages = [set() for _ in STAGES]
    references = [0] * len(STAGES)
    with_pixels = [0] * len(STAGES)
    effects = set()
    reactions = set()
    physical_rows = 0
    effect_rows = 0
    writer = csv.writer(sys.stdout, lineterminator="\n")
    if show_rows:
        writer.writerow(("id", *STAGES, "guard", "normal", "heavy", *(key + "_visible" for key in STAGES)))
    for i, visual in enumerate(visuals):
        cast, release, _, sync, impact = struct.unpack_from("<5h", image, 0x211538 + 16 * i + 4)
        row = [cast, release, sync, impact]
        if visual["id"] != i or [visual[key] for key in STAGES] != row or catalog["skills"][str(i)] != row:
            raise ValueError(f"skill row {i} differs from 611538")
        triple = struct.unpack_from("<3h", image, 0x213B78 + 6 * i)
        expected = [0, impact, impact] if i == 59 else list(triple)
        if catalog["hits"].get(str(i), [0, 0, 0]) != expected:
            raise ValueError(f"reaction row {i} differs from source selection")
        physical_rows += int(any(triple))
        effect_rows += int(any(row))
        reactions.update(value for value in triple if value)
        for index, effect in enumerate(row):
            if effect:
                stages[index].add(effect)
                effects.add(effect)
                references[index] += 1
                with_pixels[index] += int(effect in visible)
        if show_rows:
            writer.writerow((i, *row, *triple, *(int(effect in visible) for effect in row)))
    # 482D60 uses five consecutive programs for each of these eight reactions.
    variants = {base + index for base in (2001, 2007, 2012, 2018, 2023, 2029, 2052, 2057)
                if base in reactions for index in range(5)}
    ward_effects = dict(zip(("barrier", "magic_ward"), struct.unpack_from("<2h", image, 0x215E34)))
    if catalog["wards"] != ward_effects:
        raise ValueError("condition 50/51 effects differ from 615E34/615E36")
    expected_clips = effects | reactions | variants | set(ward_effects.values())
    if set(map(int, clips)) != expected_clips:
        raise ValueError("unexpected or missing EFCT program")
    if not show_rows:
        for name, refs, ids, pictured in zip(STAGES, references, stages, with_pixels):
            print(f"{name}: {refs} rows, {len(ids)} programs, {pictured} rows with sprites")
        print(f"{effect_rows} rows reference {len(effects)} distinct skill effects")
        print(f"{physical_rows} physical reaction rows, {len(reactions)} base programs")
        print(f"{len(expected_clips)} reachable programs; blank programs: {sorted(expected_clips - visible)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rows", action="store_true")
    audit(parser.parse_args().rows)
