"""Summarize paired guard, diversion and rally observations from the isolated guest."""
import argparse
import hashlib
import io
import json
from pathlib import Path
from zipfile import ZipFile

from PIL import Image, ImageChops
from devtools.isolated_vm_preflight import verify

PARTY = [3,4,9]
FIRST = "f933414d2be1d2ab575480e760986283cc8906742f34293c379f4b50583a0e96"


def pixel_changes(archive, prefix):
    def read(name):
        return Image.open(io.BytesIO(archive.read(name))).convert("RGB")
    before = prefix+"-before.png"
    ref = read(before)
    changes = []
    # Use the same centered 96x96 area from both independently captured views.
    x, y = (ref.width-96)//2, (ref.height-96)//2
    for name in sorted(archive.namelist()):
        if name.startswith(prefix+"-") and name!=before and name.endswith(".png"):
            delta = ImageChops.difference(ref,read(name)).crop((x,y,x+96,y+96))
            colors = delta.getcolors(96*96)
            changes.append(sum(n for n,rgb in colors if rgb!=(0,0,0)))
    return changes


def summarize(root, original, remake, early):
    qual = root/"qualification.json"
    verify(json.loads(qual.read_bytes()))
    digest = hashlib.sha256(qual.read_bytes()).hexdigest()
    with ZipFile(original) as nz, ZipFile(remake) as gz:
        n = json.loads(nz.read("native.json"))
        g = json.loads(gz.read("graphical.json"))
        assert n["completed"] and g["completed"] and g["engine_exit"] == 0
        assert n["qualification"] == g["qualification"] == digest
        assert n["save"] == g["initial_save"] == FIRST
        assert n["before"] == n["after"] == g["original_before"] == g["original_after"]
        d = json.loads(gz.read("display.json"))
        assert d["original"] == d["restored"]
        native = n["observations"]
        godot = g["observations"]
        rows = {}
        for label, a, b in (
                ("idle-begin","idle-start","idle-start"),("idle-end","idle-end","idle-120"),
                ("select-three","guard-selected","first-box"),("guard","guard-settled","group-still"),
                ("select-support","support-selected","select-support"),("divert","support-moving","support-moving"),
                ("redirect","support-settled","redirect-still"),("regroup","regroup-settled","regroup-still")):
            fr, to = native[a], godot[b]
            ns = fr["students"]
            selected = [s["role"] for s in ns if s["selected"]]
            assert [s["role"] for s in ns] == PARTY and selected == to["selected"]
            rows[label] = {"selected":selected, "native_clock":fr["clock"], "remake_clock":to["clock"],
                          "native_cells":[s["cell"] for s in ns],
                          "remake_cells":[to["party"][str(k)]["cell"] for k in PARTY]}
        for side in ("native_cells","remake_cells"):
            assert rows["idle-begin"][side] == rows["idle-end"][side]
            assert rows["guard"][side][1:] == rows["redirect"][side][1:]
        assert rows["guard"]["native_cells"] == rows["guard"]["remake_cells"]
        expected = [(15,38),(47,38),(31,27)]
        for i, (x,y) in enumerate(expected):
            person=native[f"standard-defence-{i}"]["students"][i]
            assert person["selected"] and native[f"standard-click-{i}"]["marker_center"] == [32*x+16,16*y+8]
            assert person["feet"] != native[f"standard-before-{i}"]["students"][i]["feet"]
            role = PARTY[i]
            state = godot[f"standard-{role}-moving"]
            member = state["party"][str(role)]
            assert state["selected"] == [role] and member["destination"] == [x,y] and member["steps"] > 0
            assert member["foot"] != godot[f"standard-{role}-order-before"]["party"][str(role)]["foot"]
        files = {p.name:{"bytes":p.stat().st_size,"sha256":hashlib.sha256(p.read_bytes()).hexdigest()}
                 for p in (qual,original,remake)}
        with ZipFile(early) as ez:
            early_run = json.loads(ez.read("native.json"))
        assert early_run["completed"] and early_run["qualification"] == digest
        assert early_run["save"] == FIRST and early_run["before"] == early_run["after"] == n["before"]
        old = early_run["observations"]
        assert old["support-moving"]["students"][0]["cell"] == [33,22]
        assert old["support-changed"]["marker_center"] == [1072,360]
        assert old["support-settled"]["students"][0]["cell"] == [29,24]
        files[early.name] = {"bytes":early.stat().st_size, "sha256":hashlib.sha256(early.read_bytes()).hexdigest()}
        return dict(save=FIRST, sources=files, observed=rows, early_native_redirect={
                    "moving_feet":old["support-moving"]["students"][0]["feet"],
                    "clicked_cell":[33,22], "final_cell":[29,24]}, goal_feedback={
                    "crop":[96,96], "native_pixels":pixel_changes(nz,"guard"),
                    "remake_pixels":pixel_changes(gz,"goal"),"native_marker":native["guard-0"]["marker_center"]},
                    standard_targets=expected, installation=n["after"], display=d)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original",type=Path)
    parser.add_argument("remake",type=Path)
    parser.add_argument("early",type=Path)
    opts=parser.parse_args()
    print(json.dumps(summarize(opts.original.parent,opts.original,opts.remake,opts.early),indent=2))
