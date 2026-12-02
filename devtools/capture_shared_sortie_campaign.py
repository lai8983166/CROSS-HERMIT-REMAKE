"""Run one rendered campaign leg inside the qualified Windows guest."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import traceback
from zipfile import ZIP_DEFLATED, ZipFile


def fingerprint(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def capture(stage, run, data, mode):
    sys.path[:0] = [str(stage), str(stage.parent / "project")]
    from capture_player_april import installation
    from devtools.native_input_isolation import require_qualified_guest

    qualification = require_qualified_guest()
    if run.parent != stage or not run.name.startswith("campaign-"):
        raise ValueError("Use a campaign directory immediately under the guest staging directory")
    run.mkdir(exist_ok=False)
    external = run / "external-empty"
    external.mkdir()
    env = os.environ.copy()
    for name in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
        folder = run / "profile" / name
        folder.mkdir(parents=True)
        env[name] = str(folder)
    env.update(DOTNET_ROOT=str(stage / "dotnet"), CROSS_HERMIT_DATA=str(data),
               CROSS_HERMIT_SAVEDATA=str(external), APRIL_PROOF=str(run))
    original = installation(data.parent)
    engine, = (stage / "engine").glob("*console.exe")
    project = stage / "project"
    script = "verify_shared_sortie_campaign.gd"
    log = run / (mode + ".log")
    with log.open("xb") as output:
        process = subprocess.run([engine, "--fullscreen", "--single-window", "--rendering-method", "gl_compatibility",
                                  "--path", project, "--script", "res://" + script, "--", mode],
                                 stdout=output, stderr=subprocess.STDOUT, env=env, timeout=1800)
    observed = installation(data.parent)
    if original != observed:
        raise ValueError("Original saves or OPTION.BIN changed during this leg")
    if process.returncode or b"ERROR:" in log.read_bytes():
        raise RuntimeError(f"Godot campaign leg failed (exit {process.returncode}, see {log.name})")
    receipt = json.loads((run / (mode + ".json")).read_bytes())
    if receipt["renderer"] == "headless" or receipt["pid"] <= 0:
        raise ValueError("Missing rendered-game process identity")
    slots = sorted((run / "profile" / "APPDATA").rglob("*.sav"))
    slot_hashes = {path.name: fingerprint(path) for path in slots}
    if not slots or receipt["week2"]["sha256"] not in slot_hashes.values():
        raise ValueError("Returned school save absent from this production profile")
    environment = {"qualification_sha256": qualification["sha256"], "original_before_and_after": observed,
                   "game_exit": process.returncode, "profile": env["APPDATA"], "production_slots": slot_hashes,
                   "project": {name: fingerprint(project / name) for name in (
                       script, "verify_player_april.gd", "ui/game_entry.gd", "ui/player_sortie_battle.gd",
                       "sim/school_sortie_session.gd", "sim/school_native_campaign.gd")}}
    (run / (mode + "-environment.json")).write_text(json.dumps(environment, indent=2), encoding="utf8")
    with ZipFile(run / (mode + ".zip"), "x", ZIP_DEFLATED) as archive:
        for path in sorted(run.iterdir()):
            if path.suffix.lower() in {".png", ".json", ".log"}:
                archive.write(path, path.name)
        for path in slots:
            if fingerprint(path) == receipt["week2"]["sha256"]:
                archive.write(path, "school-week2.SAV")
    return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", type=Path)
    parser.add_argument("run")
    parser.add_argument("data", type=Path)
    parser.add_argument("mode", choices=["new"])
    args = parser.parse_args()
    stage = args.stage.resolve()
    run = (stage / args.run).resolve()
    try:
        sys.exit(capture(stage, run, args.data.resolve(), args.mode))
    except Exception:
        if run.parent == stage and run.is_dir() and run.name.startswith("campaign-"):
            (run / (args.mode + "-failure.txt")).write_text(traceback.format_exc(), encoding="utf8")
        raise
