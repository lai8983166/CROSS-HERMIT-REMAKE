"""Keep EFCT timing and placement only. The runtime reads original pixels."""
import hashlib
import json
import struct

import pefile

import dxanim_lib as dx
from fx_export import ROOT, SOURCE, split_global_id


def build():
    data = SOURCE.read_bytes()
    assert hashlib.sha256(data).hexdigest() == "9c0a8896610e8168f324bc0ca91bc7e860024a8e54cf713db8ad33c2f8906106"
    offsets = dx.parse_dxanim(data)
    _, count, _ = dx.parse_container(data, offsets[6])
    rects = dx.parse_block5_rects(data, offsets[5], count)
    rows = json.loads((ROOT / "prototype/data/skill_visuals.json").read_bytes())["rows"]
    skills = {i: [rows[i]["cast_fx"], rows[i]["release_fx"]]
              for i in (2, 11, 20, 29, 31, 48, 55, 57, 59, 75)}
    exe = (ROOT / "analysis/hermit_game.exe").read_bytes()
    assert hashlib.sha256(exe).hexdigest() == "588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005"
    pe = pefile.PE(data=exe, fast_load=True)
    # 482D60 uses three signed shorts per attack, guard / normal / heavy.
    hits = {i: struct.unpack("<3h", pe.get_data(0x213B78 + 6*i, 6)) for i in range(len(rows))}
    hits = {i: v for i, v in hits.items() if any(v)}
    # The area spell dispatches its impact directly, outside the physical table.
    hits[59] = (0, rows[59]["impact_fx"], rows[59]["impact_fx"])
    hit_ids = {k for triple in hits.values() for k in triple if k}
    heals = {i: rows[i]["impact_fx"] for i in (29, 31, 48)}
    clips = {}
    for key in sorted(set(heals.values()) | hit_ids | {1030,3069} | {k for pair in skills.values() for k in pair if k}):
        raw = dx.interpret_animation(data, *split_global_id(key), offs=offsets)
        steps = []
        for step in raw["steps"]:
            layers = []
            for layer in step["layers"]:
                frame = layer["frame"]
                w, h, x, y = rects[frame]
                layers.append([frame, x-w//2+layer["x"], y-h//2+layer["y"],
                               layer["flip_x"], layer["flip_y"], layer["draw_group"]])
            steps.append(dict(duration_ticks=step["duration_ticks"], layers=layers))
        clips[key] = dict(loop_from=raw["loop_from"], duration=raw["duration_ticks"], steps=steps)
    return dict(skills=skills, hits=hits, heals=heals, clips=clips)


if __name__ == "__main__":
    out = ROOT / "prototype/data/sortie_light.json"
    out.write_bytes((json.dumps(build(), separators=(",", ":"))+"\n").encode())
