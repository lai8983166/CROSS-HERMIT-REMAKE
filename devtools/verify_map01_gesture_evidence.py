"""Recheck observed MAP01 inputs, final cells, directional samples, raster crops and source identities."""
import argparse
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT/".venv-audit/native-worker/map01-gestures-20261202"
MANIFEST = ROOT/"analysis/map01-gestures.json"
FIRST = "f933414d2be1d2ab575480e760986283cc8906742f34293c379f4b50583a0e96"
POINTS = [[1,250],[0,250],[1022,250],[1023,250],[500,1],[500,0],[500,766],[500,767]]
FINALS = [[[33,22],[31,22],[31,24]],[[32,21],[32,19],[33,20]],[[31,23],[31,25],[33,23]]]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def verify(directory, manifest):
    for name, fingerprint in manifest["files"].items():
        path=directory/name
        assert path.stat().st_size==fingerprint["bytes"] and digest(path.read_bytes())==fingerprint["sha256"],name
    qualification=json.loads((directory/"qualification.json").read_bytes())
    assert qualification["verification"]["input_isolation_preflight_passed"]
    assert qualification["verification"]["d3d8_preflight_passed"]
    qsha=digest((directory/"qualification.json").read_bytes())
    def original(name):
        with ZipFile(directory/name) as archive:
            data=json.loads(archive.read("native.json"))
        assert data["completed"] and data["qualification"]==qsha and data["save_sha256"]==FIRST
        assert data["before"]==data["after"] and data["before"]["original_saves"]==56
        return data
    native=original("native.zip")
    localized_qualification=json.loads((directory/"qualification-big5.json").read_bytes())
    assert localized_qualification["verification"]["input_isolation_preflight_passed"]
    with ZipFile(directory/"panels-big5.zip") as archive:
        panels=json.loads(archive.read("native.json"))
        assert panels["guest_acp"]==950 and panels["completed"] and panels["before"]==panels["after"]==native["before"]
        assert panels["qualification"]==digest((directory/"qualification-big5.json").read_bytes())
        for i in range(3):
            assert [u["selected"] for u in panels[f"portrait-{i}"]["students"]]==[int(j==i) for j in range(3)]
    formation=original("formation.zip")
    allocation=original("allocation.zip")
    assert [u["selected"] for u in native["box"]["students"]]==[1,1,1]
    assert [u["selected"] for u in native["blank-left"]["students"]]==[0,0,0]
    for i in range(3):
        assert [u["selected"] for u in native[f"portrait-{i}"]["students"]]==[int(j==i) for j in range(3)]
    for i, point in enumerate(POINTS):
        edge=native[f"edge-{i}"]
        assert edge["point"]==point
        a,b=edge["samples"][0],edge["samples"][-1]
        assert b[1]>a[1] and (a[2]==b[2])==(i%2==0)
        if i%2:
            axis=int(i>=4)
            assert b[2][axis]==[0,1024,0,968][i//2]
            moving=[(a,b) for a,b in zip(edge["samples"],edge["samples"][1:]) if a[2][axis]!=b[2][axis]]
            assert any(abs(b[2][axis]-a[2][axis])==16*(b[1]-a[1]) for a,b in moving)
    for name,slot,center in [("spring",246,[31,30]),("tower",245,[17,39]),("gate",248,[31,43])]:
        key=name+"-center"
        rows=native[key]
        goals=[r[5] for r in rows]
        assert native[key+"-cursor"][-1]==slot
        assert [center[0]*32+16,center[1]*16+8] in goals
        assert goals[0]!=goals[-1] and center not in [r[1] for r in rows]
    directions=set()
    for key, rows in native.items():
        if type(rows)!=list or not rows or type(rows[0])!=list or len(rows[0])!=9:continue
        for a,b in zip(rows,rows[1:]):
            if a[6]==b[6] and a[7]==b[7]==3 and a[2]!=b[2]: directions.add(b[6])
    assert directions=={1,2,3,4,6,7,8,9}
    for data in (formation,allocation):
        for i,cells in enumerate(FINALS):
            rows=data[f"formation-{i}-13"]["students"]
            assert [r["cell"] for r in rows]==cells and all(r["animation"]!=3 for r in rows)
    assert allocation["allocation"] and {row[1] for row in allocation["allocation"]}==set(range(5))
    with ZipFile(directory/"remake.zip") as archive:
        remake=json.loads(archive.read("graphical.json"))
        display=json.loads(archive.read("display.json"))
        assert "error.txt" not in archive.namelist() and b"ERROR:" not in archive.read("engine.log")
        assert display["original"]==display["restored"]
        assert remake["qualification"]==qsha and remake["completed"] and remake["initial_save"]==FIRST
        assert remake["original_before"]==remake["original_after"]==native["before"]
        assert remake["box"]["selected"]==[3,4,9]
        assert [u[1:3] for u in remake["group-later"]["units"]]==FINALS[0]
        for key,sha in remake["source_lf_sha256"].items():
            src=(ROOT/"devtools" if key=="verify_map01_gestures.gd" else ROOT/"prototype")/key
            assert digest(src.read_bytes().replace(b"\r\n",b"\n"))==sha,key
        for i,point in enumerate(POINTS):
            observed,a,b=remake[f"edge-{i}"]
            assert observed==point and (a==b)==(i%2==0)
        for name,center in [("spring",[31,30]),("tower",[17,39]),("gate",[31,43])]:
            for phase in ("approach","center","beyond"):
                key=name+"-"+phase
                rows=remake[key]
                endpoint=rows[-1][1][1:5]
                assert all(r[1][1:5]==endpoint for r in rows[-5:]),key
                if phase=="center":assert center not in [r[1][1:3] for r in rows]
                else:assert rows[-1][1][1:3]==native[key][-1][1]
                assert archive.read(key+".png").startswith(bytes.fromhex("89504e47")),key
        for name in ("panel-0","panel-1","panel-2","panel-empty","drag-held","spring-center","spring-beyond"):
            assert archive.read(name+".png").startswith(b"\x89PNG\r\n\x1a\n"),name
    return dict(directions=sorted(directions),original_stable_cells=FINALS,original_saves=native["after"]["original_saves"],
                remake_party=remake["box"]["selected"],archive_files=len(manifest["files"]))


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root",type=Path,default=EVIDENCE)
    args=parser.parse_args()
    print(json.dumps(verify(args.root,json.loads(MANIFEST.read_bytes()))))
