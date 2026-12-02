"""Validate the phase-one original-game baseline from its sealed local evidence."""
import argparse
import hashlib
import json
from pathlib import Path

from devtools.compare_m3_native_saves import snapshot


def verify(directory, manifest):
    for entry in manifest["files"]:
        path = directory / entry["name"]
        if path.stat().st_size != entry["bytes"] or hashlib.sha256(path.read_bytes()).hexdigest() != entry["sha256"]:
            raise ValueError(f"Evidence differs: {entry['name']}")
    records = [json.loads(line) for line in (directory / "inputs.jsonl").read_bytes().splitlines()]
    start = next(i for i, (_, action, _) in enumerate(records) if action == ["start"])
    records = records[start:]
    pid = records[0][2]["pid"]
    if records[0][2]["saves"] or records[0][2]["before"]["selector"] != 0:
        raise ValueError("Missing cold opening with empty saves")
    stages = []
    confirmed_actions = []
    for _, action, row in records:
        if row["pid"] != pid:
            raise ValueError("Native process changed during the new game")
        for key in ("before", "after"):
            stage = row[key]["selector"]
            if not stages or stages[-1] != stage:
                stages.append(stage)
        if action[0] == "click":
            confirmed_actions.append((row["before"]["selector"], tuple(map(int, action[1:]))))
    required = iter(stages)
    for stage in (0, 1, 0, 1, 13, 1, 6, 8, 6, 9, 13, 9, 16, 11, 12, 6, 8, 9, 13):
        if not any(observed == stage for observed in required):
            raise ValueError(f"Missing player transition to scene {stage} in {stages}")
    clicks = iter(confirmed_actions)
    for target in [(1, (313, 539)), (13, (638, 639)), (1, (313, 505)), (8, (917, 741)),
                   (9, (132, 17)), (13, (293, 257)), (9, (374, 57)), (9, (456, 404)),
                   (11, (520, 727)), (9, (132, 17)), (13, (293, 257))]:
        if not any(observed == target for observed in clicks):
            raise ValueError(f"Missing original player action {target}")
    results = []
    for name, date in (("prebattle.sav", [4, 1]), ("returned.sav", [4, 2])):
        raw = (directory / name).read_bytes()
        state = snapshot(raw, hashlib.sha256(raw).hexdigest())
        if state["date"] != date or state["roster"] != [3, 4, 9] or state["teachers"] != [101]:
            raise ValueError(f"Different school origin in {name}")
        results.append({k: state[k] for k in ("sha256", "date", "roster", "teachers", "selected_mission", "global_score")})
    if [row["selected_mission"] for row in results] != [1, 2]:
        raise ValueError("The first mission did not advance to the second")
    if not results[0]["global_score"] == 0 < results[1]["global_score"]:
        raise ValueError("Missing first battle reward")
    return {"pid": pid, "observed_scene_samples": stages, "saves": results}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("manifest", type=Path)
    args = parser.parse_args()
    print(json.dumps(verify(args.directory, json.loads(args.manifest.read_bytes())), indent=2))
