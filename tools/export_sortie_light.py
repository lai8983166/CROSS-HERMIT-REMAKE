"""Export the sortie's skill/physical effect references and EFCT timelines."""
import argparse
import hashlib
import json
import struct

import pefile

import dxanim_lib as dx
from sortie_effect_clock import AttachedEffectClock
from fx_export import ROOT, SOURCE
from skill_visual_export import DETAIL_COUNT, DETAIL_STRIDE, DETAIL_VA, EXE, IMAGE_BASE, NEXT_TABLE_VA


OUTPUT = ROOT / "prototype/data/sortie_light.json"
EXE_SHA256 = "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
EFCT_SHA256 = "9c0a8896610e8168f324bc0ca91bc7e860024a8e54cf713db8ad33c2f8906106"
# 482D60 adds rand()%5 for these base effects after selecting a physical reaction.
VARIANT_BASES = {2001, 2007, 2012, 2018, 2023, 2029, 2052, 2057}


def checked_bytes(path, digest):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError(f"unexpected SHA-256 for {path}")
    return data


def build():
    image = checked_bytes(EXE, EXE_SHA256)
    pe = pefile.PE(data=image, fast_load=True)
    detail = pe.get_data(DETAIL_VA - IMAGE_BASE, DETAIL_COUNT * DETAIL_STRIDE)
    # Keep zero rows. Columns 0/1 are the established caster-side lookup.
    # Columns 2/3 resolve the target sync/impact independently from physical hits.
    skills = {}
    for index in range(DETAIL_COUNT):
        cast, release, _, sync, impact = struct.unpack_from("<5h", detail, index * DETAIL_STRIDE + 4)
        skills[index] = [cast, release, sync, impact]
    physical = pe.get_data(NEXT_TABLE_VA - IMAGE_BASE, DETAIL_COUNT * 6)
    hits = {i: triple for i, triple in enumerate(struct.iter_unpack("<3h", physical)) if any(triple)}
    hit_ids = {effect for triple in hits.values() for effect in triple if effect}
    variant_ids = {base + offset for base in VARIANT_BASES & hit_ids for offset in range(1, 5)}
    # The sortie's existing area-damage feedback selects the direct impact for 59.
    hits[59] = (0, skills[59][3], skills[59][3])
    heals = {i: skills[i][3] for i in (29, 31, 48)}
    effects = {effect for row in skills.values() for effect in row if effect}
    # 48FC10 and 48FCA0 attach these effects on condition 50/51 entering slot 4.
    barrier, magic_ward = struct.unpack("<2h", pe.get_data(0x215E34, 4))
    wards = {"barrier": barrier, "magic_ward": magic_ward}
    effects.update(hit_ids | variant_ids | set(wards.values()))

    data = checked_bytes(SOURCE, EFCT_SHA256)
    offsets = dx.parse_dxanim(data)
    _, count, _ = dx.parse_container(data, offsets[6])
    rects = dx.parse_block5_rects(data, offsets[5], count)
    clock = AttachedEffectClock(image, data, offsets)
    clips = {}
    for key in sorted(effects):
        raw = clock.timeline(key)
        steps = []
        for step in raw["steps"]:
            layers = []
            for layer in step["layers"]:
                frame = layer["frame"]
                w, h, x, y = rects[frame]
                # 40B0F0 uses descriptor byte +6's low bits as the drawing mode
                # and +7 as opacity. Mode zero resets opacity to 255.
                mode = layer["flags"] & 3
                alpha = layer["palette"] if mode else 255
                # 40B0F0 zero-extends the rectangle coordinates, including the
                # original (-1,-1) offscreen position of the one-pixel frames.
                layers.append([frame, (x & 0xffff) - w // 2 + layer["x"],
                               (y & 0xffff) - h // 2 + layer["y"],
                               layer["flip_x"], layer["flip_y"], layer["draw_group"], mode, alpha, layer["work"]])
            steps.append(dict(duration_ticks=step["duration_ticks"], layers=layers, work=step["work"]))
        clips[key] = dict(loop_from=raw["loop_from"], duration=raw["duration_ticks"], steps=steps)
    return dict(skills=skills, hits=hits, heals=heals, wards=wards, clips=clips)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="compare the checked-in catalog to a fresh export")
    args = parser.parse_args()
    encoded = (json.dumps(build(), separators=(",", ":")) + "\n").encode()
    if args.check:
        if OUTPUT.read_bytes() != encoded:
            raise SystemExit(f"stale catalog: {OUTPUT}")
        print(f"{OUTPUT.name}: {len(encoded)} bytes match the source")
    else:
        OUTPUT.write_bytes(encoded)
