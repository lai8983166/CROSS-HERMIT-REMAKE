"""Reconstruct both captured windows, check their physical inputs and replay each native settlement."""
import argparse
import json
from pathlib import Path
import struct
from zipfile import ZipFile

import numpy as np
from PIL import Image

from devtools.player_flow_frames import APRIL_REPORT, NATIVE, Frames, native_strips, pack, pixels, seal_native
from devtools.verify_original_player_frames import PARENT, ROOT, digest
from devtools.verify_player_april_proof import BASE, CHAR_STRIDE, native_return, saved_state
from devtools.verify_player_first_sight import compare as first_sight

FOLDER = ROOT / ".venv-audit/native-worker/player-flow-acceptance-20261202"
REPORT = ROOT / "analysis/original-player-flow.json"
MODES = ("new", "resume", "resume-first")
PAGES = {"003": 153, "004": 16, "005": 9, "006": 141, "007": 43, "008": 73, "009": 13}


def parsed(archive, name):
    return json.loads(archive.read(name))


def text_sha(path):
    return digest(path.read_bytes().replace(b"\r\n", b"\n"))


def inputs(archive, route, mode, receipt, pad):
    rows = [json.loads(s) for s in archive.read(f"{route}/{mode}-inputs.jsonl").splitlines()]
    assert [r["n"] for r in rows] == list(range(1, receipt["input_count"] + 1))
    for r in rows:
        if r["kind"] in ("click", "button"):
            x, y = r["player"]
            assert r["client"] == [x+pad, y]
    return rows


def compare_route(originals, rows):
    rows = [row for row in rows if not row.get("probe")]
    observed = [tuple(r["player"]) for r in rows if r["kind"] == "click" and r["button"] == 1]
    original_log = originals.get("inputs.jsonl").splitlines()
    records = [json.loads(line) for line in original_log]
    native = [record[1] for record in records]
    points = [(int(x),int(y)) for op in native if op[0] == "click" for x,y in [op[1:]]]
    cursor = iter(observed)
    for point in points:
        if not any(actual == point for actual in cursor):
            raise ValueError(f"Missing ordered native input {point}")
    issued = next(r[2]["issued"] for r in records if r[1][0] == "orders")
    assert [r["player"] for r in rows if r.get("button") == 2] == [order[-2:] for order in issued]
    return len(points)


def check_save(first, second, original_return, new):
    assert new["week1"]["sha256"] == digest(first)
    assert len(second) == len(first) == 198356 and new["week2"]["sha256"] == digest(second)
    assert new["orders"] == [[3,15,38],[4,47,38],[9,31,27]] and new["pages"] == PAGES
    assert new["facts"]["result_selector"] == 1 and new["score"]["total_delta"] == 16533
    assert all(u["count_field_aa"] == u["status_field_ae"] == 0 for u in new["facts"]["units"])
    expected = sum(b if b < 128 else b - 256 for b in second[:44]+second[48:])
    assert expected == struct.unpack_from("<i", second, 44)[0]
    deltas = {i for i, (a,b) in enumerate(zip(second, original_return)) if a != b}
    fields = {"checksum": set(range(44,48)), "loot": set(range(0x7AACAC-BASE,0x7AACAC-BASE+720)),
              "skills": {0x7BC6AC-BASE+role*CHAR_STRIDE+0xB8+12*i for role in [3,4,9] for i in range(84)}}
    assert deltas <= set.union(*fields.values())
    replay = native_return(first, digest(first), {"score":new["score"], "facts":new["facts"],
                                                 "state":saved_state(second, new["award"])})
    return {key: len(deltas & addresses) for key, addresses in fields.items()}, replay


def supplementary(folder):
    reg_path, scale_path = folder/"regressions.json", folder/"scaled.json"
    reg = json.loads(reg_path.read_bytes())
    for name in ("chapters","endings","adventure","field_orders","strategies","dialogue","saves","cinema","sound","media"):
        assert reg[name]["exit"] == 0 and not reg[name]["stderr_errors"]
    assert json.loads(reg["chapters"]["tail"][-1])["paths"] == 186
    assert json.loads(reg["endings"]["tail"][-1])["inheritance_bytes_compared"] == 198356
    assert [int(line.split("grade=")[1][0]) for line in reg["adventure"]["tail"]] == [1,3,5]
    assert "five skills and independent command replay: 0 failures" in reg["field_orders"]["tail"][-1]
    assert "standby, healer and replay: 0 failures" in reg["strategies"]["tail"][-1]
    assert json.loads(reg["dialogue"]["tail"][-1])["waits"] == PAGES
    assert "45 checks, 0 failures" in reg["saves"]["tail"][-1]
    assert "M6_CINEMA_OK" in reg["cinema"]["tail"] and "M6 MEDIA PASS" in reg["media"]["tail"][-1]
    assert "PASS school, chapter ownership" in reg["sound"]["tail"][-1]
    scales = json.loads(scale_path.read_bytes())
    assert [r["client"] for r in scales] == [[1280,720],[1536,864]]
    assert [r["content"] for r in scales] == [[160,0,960,720],[192,0,1152,864]]
    assert all(r["right_and_left_bar_ignore_skip"] and r["bottom_right_story_advance"] and
               r["loaded_and_canceled"] and r["renderer"]=="Windows" for r in scales)
    return {"regressions_sha256":digest(reg_path.read_bytes()), "scaled_sha256":digest(scale_path.read_bytes()),
            "qualified_guest_sha256":digest((folder/"qualification.json").read_bytes()), "scales":scales,
            "first_notice_ground_visibility":first_sight()}


def strategies(route, archive, native, env, new, width):
    receipt = parsed(archive, route+"/stances.json")
    assert receipt["renderer"]=="Windows" and all(receipt["checks"].values())
    assert receipt["first_sha256"]==new["week1"]["sha256"]
    assert receipt["strip_rect"]==[462,649,154,36]
    box=receipt["geometry"]["client"]
    assert box[2:]==[width,768] and [receipt["pid"],*box] in env["windows"]["stances"]
    assert b"ERROR:" not in archive.read(route+"/stances.log") and b"SVGA3D" in archive.read(route+"/stances.log")
    reference = native_strips(native)
    raw_name = route+"/stance-buttons.rgb"
    if raw_name in archive.namelist():
        raw=archive.read(raw_name)
    else:
        raw=b"".join(reference)
        assert archive.read(route+"/stance-buttons-sha256.txt").decode()==digest(raw)
    original=parsed(native,"native.json")
    assert original["before"]==original["after"]==env["original_installation"]
    assert original["qualification_sha256"]==env["qualification_sha256"]
    assert original["first_sha256"]==receipt["first_sha256"] and original["initial"]==receipt["initial"]
    observations=receipt["observations"]
    assert len(observations)==len(original["observations"])==6 and len(raw)==154*36*3*6
    details=[]
    for i,(row,ref) in enumerate(zip(observations,original["observations"])):
        assert row["clicked"]==ref["clicked"] and row["from"]==ref["from"] and row["to"]==ref["to"]
        changes=row["commands_added"]
        if ref["from"]==ref["to"]:
            assert not changes
        else:
            assert len(changes)==1 and changes[0][1:]==[18,9,ref["clicked"]]
        data=raw[i*16632:(i+1)*16632]
        other=reference[i]
        assert digest(data)==row["rgb_sha256"] and digest(other)==ref["rgb_sha256"]
        assert data==other, f"Different visible command buttons in {route}, click {i+1}"
        diff=np.frombuffer(data,np.uint8).reshape(-1,3).astype(np.int16)-np.frombuffer(other,np.uint8).reshape(-1,3)
        details.append({"from":row["from"],"to":row["to"], "different_pixels":int(diff.any(axis=1).sum()),
                        "mean_channel_error":round(float(np.abs(diff).mean()),3)})
    return {"pid":receipt["pid"],"checks":len(receipt["checks"]),"native_and_replayed":details}


def verify(proof, export=None):
    parent = json.loads(PARENT.read_bytes())
    runs = {}
    native_file=proof.parent/"native-strategies.zip"
    with ZipFile(proof) as archive, ZipFile(native_file) as native:
        frames = Frames(archive)
        try:
            frames.index = parsed(archive, "frames.json")
            original_first, original_return = [frames.originals.get(k) for k in ("prebattle.sav","returned.sav")]
            required_frames = set(frames.april_index) | {k+".png" for k in ("cold-opening","idle-opening","title",
                "empty","cancel","save-list","save-selected","battle-opening","title-focus","selected-skill")}
            for route, width in [("narrow",1024), ("wide",1360)]:
                pad = (width-1024)//2
                env = parsed(archive, route+"/environment.json")
                assert env["requested"] == [width,768]
                assert env["qualification_sha256"] == digest((proof.parent/"qualification.json").read_bytes())
                storage = env["original_installation"]
                assert storage["original_saves"] == parent["preservation"]["preserved"]
                assert storage["original_saves_sha256"] == parent["preservation"]["sha256"]
                assert storage["options_sha256"] == parent["option_bin_sha256"]
                for name, sha in env["sources"].items():
                    drivers = ("verify_player_flow.gd","verify_player_april.gd","verify_player_scaled_input.gd","verify_player_stance_buttons.gd")
                    path = ROOT / ("devtools" if name in drivers else "prototype") / name
                    assert text_sha(path) == sha, name
                receipts = {mode: parsed(archive, f"{route}/{mode}.json") for mode in MODES}
                new = receipts["new"]
                save_cancel = new["save_cancel"]
                assert save_cancel["writes"] == 0 and save_cancel["entries"] == 1
                assert save_cancel["before_sha256"] == save_cancel["after_sha256"] == new["week1"]["sha256"]
                pids = [r["pid"] for r in receipts.values()]
                assert len(set(pids)) == 3 and new["idle"]["input_before"] == new["idle"]["input_after"]
                assert 45000 <= new["idle"]["elapsed_ms"] < 160000
                assert set(frames.index[route]) == required_frames
                events, recorded, cells = {}, set(), {}
                for mode, receipt in receipts.items():
                    log = archive.read(f"{route}/{mode}.log")
                    assert b"SVGA3D" in log and b"ERROR:" not in log and receipt["renderer"] == "Windows"
                    box = receipt["geometry"]["client"]
                    assert box[2:] == [width,768] and receipt["geometry"]["content"] == [pad,0,1024,768]
                    assert any(s==[receipt["pid"],*box] for s in env["windows"][mode])
                    assert receipt["checks"] and all(receipt["checks"].values())
                    events[mode] = inputs(archive, route, mode, receipt, pad)
                    for label, frame in receipt["frames"].items():
                        assert frame["client"] == box and frame["content"] == [pad,0,1024,768]
                        recorded.add(label+".png")
                assert recorded == required_frames
                native_inputs = compare_route(frames.originals, events["new"])
                for mode, week in [("resume",2),("resume-first",1)]:
                    assert receipts[mode]["next_mission"] == week
                    assert receipts[mode]["resumed"] == {k:v for k,v in new[f"week{week}"].items() if k!="sha256"}
                differences, replay = check_save(original_first, archive.read(route+"/week2.SAV"), original_return, new)
                for name in sorted(required_frames):
                    actual = frames.read(route, name)
                    full = np.pad(actual, ((0,0),(pad,pad),(0,0)))
                    assert digest(full.tobytes()) == frames.index[route][name]["window_rgb_sha256"]
                    if name[:-4] in NATIVE:
                        native_name = NATIVE[name[:-4]]+".png"
                        ref = pixels(frames.originals.get(native_name))
                        cells[name] = {"native_file":native_name, "different_pixels":int(np.any(actual!=ref,axis=2).sum())}
                        if name == "orders.png":
                            slots = np.s_[608:644,462:536]
                            old = frames.base("april", name)
                            cells[name]["first_two_slots"] = {"rect":[462,608,74,36],
                                "before_different_pixels":int(np.any(old[slots]!=ref[slots],axis=2).sum()),
                                "now_different_pixels":int(np.any(actual[slots]!=ref[slots],axis=2).sum())}
                    else:
                        cells[name] = {}
                    if route == "wide":
                        center = frames.read("narrow",name)
                        cells[name]["narrow_different_pixels"] = int(np.any(actual!=center,axis=2).sum())
                    if export:
                        folder = export / route
                        folder.mkdir(exist_ok=True,parents=True)
                        Image.fromarray(full).save(folder/name)
                runs[route] = dict(pids=pids, client=box, desktop=env["desktop"], content=[pad,0,1024,768],
                    idle_ms=new["idle"]["elapsed_ms"], checks={m:len(receipts[m]["checks"]) for m in MODES},
                    input_events={m:len(events[m]) for m in MODES}, ordered_native_clicks=native_inputs,
                    weeks=[new["week1"],new["week2"]], returned_differences=differences, original_replay=replay,
                    clock=new["clock"], frames=cells, raw_capture_sha256=archive.read(route+"/raw-capture-sha256.txt").decode())
                runs[route]["strategy_check"]=strategies(route,archive,native,env,new,width)
                assert runs[route]["strategy_check"]["pid"] not in pids
        finally:
            frames.close()
    return dict(parent_original_lf_sha256=text_sha(PARENT),parent_april_lf_sha256=text_sha(APRIL_REPORT),
                local_archive=proof.relative_to(ROOT).as_posix(), archive_bytes=proof.stat().st_size,
                archive_sha256=digest(proof.read_bytes()), native_commands_sha256=digest(native_file.read_bytes()),
                supplementary=supplementary(proof.parent), runs=runs)


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--proof",type=Path,default=FOLDER/"proof.zip")
    p.add_argument("--seal",type=Path,nargs=2,metavar=("NARROW_CAPTURE","WIDE_CAPTURE"))
    p.add_argument("--native-capture",type=Path,help="Seal a fresh guest native.json and six strategy strips")
    p.add_argument("--export",type=Path,help="Write reconstructed full client PNGs under this directory")
    p.add_argument("--record",action="store_true")
    args = p.parse_args()
    if args.native_capture:
        seal_native(args.native_capture,args.proof.parent/"native-strategies.zip")
    if args.seal:
        pack(args.proof,*args.seal)
    result = verify(args.proof.resolve(),args.export)
    if args.record:
        REPORT.write_text(json.dumps(result,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    elif result != json.loads(REPORT.read_bytes()):
        raise ValueError("The opening acceptance differs from its recorded run")
    for route, row in result["runs"].items():
        print(route, len(row["frames"]), "frames;", row["ordered_native_clicks"],"ordered native clicks;",row["original_replay"])
