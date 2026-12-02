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


def fourth_contact(archive, digest, route):
    sample = read_run(archive, digest)
    assert sample["actions"] == route["actions"] and sample["stops"] == route["stops"]
    frames = {clock: (units, occupancy) for clock, units, occupancy in sample["contacts"]}
    assert set(range(2468,2481)) <= frames.keys() and set(range(2518,2534)) <= frames.keys()
    stop = [976,408]
    assert frames[2472][0][2][12:16] == [32,23,33,23]
    assert frames[2473][1] == [0,1] and frames[2474][1] == [1,1]
    assert frames[2474][0][0][12:16] == [31,24,31,23]
    assert all(frames[c][0][2][4:6] == stop for c in (2472,2473,2474,2475,2526))
    assert frames[2475][0][0][4:6] == [1008,424] and frames[2527][0][2][4:6] == [1040,408]
    return {"sample_clocks":[2472,2473,2474,2475,2526,2527],
            "cell_occupancy":[frames[c][1] for c in (2472,2473,2474,2475,2526,2527)],
            "replacement_clocks":{"3":2475,"9":2527}, "queried_cells":[[31,24],[30,25]]}


def blocked_targets(path, digest):
    r = read_run(path, digest)
    assert [a["cell"] for a in r["actions"]] == [[34,22],[28,24]]
    assert [a["consumed"]-a["clock"] for a in r["actions"]] == [2,2]
    rows = dict(r["player_targets"])
    for clock,goal in [(254,[1104,360]),(255,[1008,360]),(1452,[912,392]),(1453,[944,376])]:
        assert [unit[2:] for unit in rows[clock]] == [goal*2]*3
    assert r["stops"][0][2] == [[33,23],[33,21],[32,22]]
    assert r["stops"][-1][2] == [[29,23],[30,24],[29,25]]
    packets = dict(r["route_packets"])
    for clock in (254,256,258,320,360,413,1452,1454,1456,1518,1558,1611):
        assert len(packets[clock]) == 3
        for _, targets, regions, local in packets[clock]:
            assert [len(bytes.fromhex(x)) for x in (targets,regions,local)] == [20,24,20]
    return {"name":path.stem,"actions":r["actions"],"stops":r["stops"]}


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
    contacts = root/"nativeContact.zip"
    blocked = root/"nativeBlocked3.zip"
    return {"fourth_order":fourth_contact(contacts,digest,b), "idle":{"first_background_claim":claim(idle,1104,242), "sampled_until":idle["stops"][-1][0],
                    "active_patrols_at_start":16,"startup_samples":[t for t,_ in idle["ai_start"]]},"save":FIRST,"sources":{p.name:{"bytes":p.stat().st_size,"sha256":hashlib.sha256(p.read_bytes()).hexdigest()} for p in [*paths,idle_path,contacts,blocked]},
            "routes":[{"name":p.stem,"actions":r["actions"],"stops":r["stops"]} for p,r in zip(paths,[a,b])]+[blocked_targets(blocked,digest)],
            "native_claims":claims, "counter_changes_without_warmup":[[e["clock"],*e["counter"]] for e in b["changes"]],
            "clean_run_sampling_gaps":b["gaps"]}


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory",type=Path)
    print(json.dumps(summarize(parser.parse_args().directory),indent=2))
