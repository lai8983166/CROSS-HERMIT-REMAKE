"""Recover the command clocks, final cells and the first patrol claim from isolated MAP01 runs."""
import argparse
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile

from devtools.verify_sortie_comparison import FIRST
from devtools.isolated_vm_preflight import verify


def read_run(path, qualification):
    with ZipFile(path) as archive:
        data = json.loads(archive.read("native.json"))
    assert data["completed"] and data["save"] == FIRST and data["qualification"] == qualification
    assert data["before"] == data["after"]
    return data["rally"]


def claim(rally, clock, slot):
    event, = [e for e in rally["changes"] if e["clock"] == clock]
    changed, = [r for r in event["rows"] if r[0] == clock and r[1] == slot and r[2][9:11] != r[3][9:11]]
    _, _, before, after = changed
    assert before[7:9] == after[7:9] == before[9:11]
    assert before[15:17] == after[15:17]
    cell = [before[7]//32,before[8]//16]
    state = {int(k):row for k,row in rally["opening"][2].items()}
    for t, actor, *row in rally["patrol"]:
        if t > clock:break
        state[actor] = [state[actor][0], *row]
    peers = [i for i,r in state.items() if i != slot and r[1] == 1 and r[5:7] == cell]
    return {"clock":clock, "slot":slot, "character":before[0], "route":before[2],
            "actor_cell":before[5:7], "foot":before[15:17], "requested":cell,
            "new_goal":[after[9]//32,after[10]//16], "counter":event["counter"], "occupants":peers}


def summarize(root):
    qual = (root/"qualification.json").read_bytes()
    verify(json.loads(qual))
    digest = hashlib.sha256(qual).hexdigest()
    paths = [root/n for n in ("nativeRally1.zip","nativeRally2.zip")]
    a, b = [read_run(path,digest) for path in paths]
    assert a["stops"] == b["stops"] and [x["cell"] for x in a["actions"][1:]] == [x["cell"] for x in b["actions"]]
    assert [x["consumed"]-x["clock"] for x in b["actions"]] == [2]*4
    assert [x["cell"] for x in b["actions"]] == [[31,22],[32,19],[31,23],[30,25]]
    claims = [claim(b,t,s) for t,s in [(1104,242),(1392,239),(1793,242)]]
    assert [c["occupants"] for c in claims] == [[243],[238],[243]]
    assert claims[-1]["counter"] == [2,3] and claims[-1]["new_goal"] == [29,72]
    pair = next(e for e in b["changes"] if e["clock"]==1793)
    assert not any(left <= 1793 <= right for left,right in b["gaps"])
    assert all(r[1]==242 for r in pair["rows"])
    idle_path = root/"nativeRallyIdle2.zip"
    idle = read_run(idle_path, digest)
    assert idle["actions"] == [] and idle["gaps"] == [] and idle["opening"][0] == 0
    assert [t for t,_ in idle["ai_start"]] == [0,1,2,4,8,16,24,40,60,80]
    assert all(len(rows)==16 and all(len(bytes.fromhex(row[2]))==0x58 for row in rows) for _,rows in idle["ai_start"])
    assert all(row[2]==[[32,15],[33,14],[31,14]] for row in idle["stops"])
    assert idle["changes"][0]["clock"] == 1104 and claim(idle,1104,242)["occupants"] == [243]
    return {"idle":{"first_background_claim":claim(idle,1104,242), "sampled_until":idle["stops"][-1][0],
                    "active_patrols_at_start":16,"startup_samples":[t for t,_ in idle["ai_start"]]},"save":FIRST,"sources":{p.name:{"bytes":p.stat().st_size,"sha256":hashlib.sha256(p.read_bytes()).hexdigest()} for p in [*paths,idle_path]},
            "routes":[{"name":p.stem,"actions":r["actions"],"stops":r["stops"]} for p,r in zip(paths,[a,b])],
            "native_claims":claims, "counter_changes_without_warmup":[[e["clock"],*e["counter"]] for e in b["changes"]],
            "clean_run_sampling_gaps":b["gaps"]}


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory",type=Path)
    print(json.dumps(summarize(parser.parse_args().directory),indent=2))
