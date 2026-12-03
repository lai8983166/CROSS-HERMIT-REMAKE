"""Keep EFCT timing and placement only. The runtime reads original pixels."""
import hashlib
import json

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
    clips = {}
    for key in sorted({1030,3069} | {k for pair in skills.values() for k in pair if k}):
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
        clips[key] = dict(loop_from=raw["loop_from"], steps=steps)
    return dict(skills=skills, clips=clips)


if __name__ == "__main__":
    out = ROOT / "prototype/data/sortie_light.json"
    out.write_bytes((json.dumps(build(), separators=(",", ":"))+"\n").encode())
