"""Replay the M5 ending and cycle comparisons. Temporary school files stay on the worker volume."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import struct
import subprocess
from tempfile import TemporaryDirectory

from devtools.export_m5_skill_titles import OUTPUT, titles
from devtools.m5_endings import SAVES, OCTOBER_SHA, ending_cases, seal
from devtools.m5_original_inheritance import replay

ROOT = Path(__file__).resolve().parents[1]
WORKER = ROOT / ".venv-audit/native-worker"
REPORT = ROOT / "analysis/m5-acceptance.json"


def run(godot, script, arguments, directory):
    cmd = [godot, "--headless", "--path", ROOT / "prototype", "--log-file", directory / "godot.log",
           "--script", ROOT / "devtools" / script, "--", *arguments]
    env = dict(os.environ, APPDATA=str(directory), TEMP=str(directory), TMP=str(directory))
    result = subprocess.run(cmd, check=False, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env)
    output = result.stdout.decode("utf8", errors="replace")
    if result.returncode or "SCRIPT ERROR" in output or "ERROR:" in output:
        raise RuntimeError(output)
    return output.strip().splitlines()[-1]


def verify(godot, inputs, live_save):
    if titles() != json.loads(OUTPUT.read_bytes()):
        raise ValueError("remake skill names differ from original help sections")
    witness = json.loads((ROOT / "analysis/m5-original-live.json").read_bytes())
    with TemporaryDirectory(prefix="m5-replay-", dir=WORKER) as temp:
        directory = Path(temp)
        cases = ending_cases(directory, inputs)
        casefile = directory / "paths.json"
        casefile.write_text(json.dumps(cases), encoding="utf8")
        print(run(godot,"verify_m5_endings.gd",[casefile],directory))
        earth = inputs / "earth01.SAV"
        raw = earth.read_bytes()
        if hashlib.sha256(live_save.read_bytes()).hexdigest() != witness["output"]["sha256"]:
            raise ValueError("incorrect live guest save")
        expected = directory / "inherit.sav"
        expected.write_bytes(replay(raw))
        capped = bytearray(raw)
        struct.pack_into("<h", capped, 0x1a4, 99)
        capfile = directory / "cap.sav"
        capfile.write_bytes(replay(seal(capped)))
        school = json.loads(run(godot,"verify_m5_cycle.gd",
            [earth,expected,live_save,directory/"remake.sav",capfile],directory))
        return {"schema":1, "original_sources":SAVES, "ending_routes":sum("lines" in c for c in cases),
                "unmodified_save_endings":[c["chain"][-1] for c in cases[:3]],
                "controlled_score_winners":[c["selected"] for c in cases[4:15]],
                "purchase_route":{"member":7,"skill_ids":[s["skill"] for s in cases[3]["purchases"]],
                                  "ending":cases[3]["chain"][-1],
                                  "points_paid":sum(s["price"] for s in cases[3]["purchases"]),
                                  "final_personal_spending":cases[3]["purchases"][-1]["score"]},
                "october_purchase_checkpoint_sha256":OCTOBER_SHA,
                "earned_selectors":[[c["member"],c["purchases"][0]["skill"],c["selected"]] for c in cases[15:]],
                "dialogue_lines_compared":sum(len(c.get("lines",[])) for c in cases),
                "inheritance_bytes_compared":expected.stat().st_size,
                "inheritance_sha256":hashlib.sha256(expected.read_bytes()).hexdigest(),
                "cycle_cap_99_sha256":hashlib.sha256(capfile.read_bytes()).hexdigest(),
                "school":school}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot",type=Path,required=True)
    cli.add_argument("--inputs",type=Path,default=WORKER/"m3-new-baseline")
    cli.add_argument("--live-save",type=Path,default=ROOT/".venv-audit/m5-original/returned-school.sav")
    cli.add_argument("--record",action="store_true")
    args = cli.parse_args()
    result = verify(args.godot.resolve(), args.inputs.resolve(), args.live_save.resolve())
    if args.record:
        REPORT.write_text(json.dumps(result, indent=2)+"\n",encoding="utf8")
    elif result != json.loads(REPORT.read_bytes()):
        raise ValueError("M5 evidence differs from recorded identities")
    print(json.dumps(result))
