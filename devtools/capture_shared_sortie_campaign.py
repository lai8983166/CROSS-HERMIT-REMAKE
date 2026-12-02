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
    fresh = mode == "new"
    external = run / "external-empty"
    if fresh:
        run.mkdir()
        external.mkdir()
    else:
        first = json.loads((run / "new.json").read_bytes())
        with ZipFile(run / "new.zip") as prior:
            if prior.read("new.json") != (run / "new.json").read_bytes():
                raise ValueError("First-process receipt changed")
        visible = Path(first["week2"]["path"]).resolve()
        if not visible.is_relative_to(run / "profile") or fingerprint(visible) != first["week2"]["sha256"]:
            raise ValueError("First process's actual player save changed before restart")
    env = os.environ.copy()
    for name in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
        folder = run / "profile" / name
        if fresh:
            folder.mkdir(parents=True)
        elif not folder.is_dir():
            raise ValueError(f"Missing profile directory {folder}")
        env[name] = str(folder)
    env.update(DOTNET_ROOT=str(stage / "dotnet"), CROSS_HERMIT_DATA=str(data),
               CROSS_HERMIT_SAVEDATA=str(external), APRIL_PROOF=str(run))
    original = installation(data.parent)
    engine, = (stage / "engine").glob("*console.exe")
    project = stage / "project"
    script = "verify_shared_sortie_campaign.gd" if fresh else "verify_shared_sortie_second.gd"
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
    slot_root = run / "profile" / "APPDATA"
    slots = sorted(path for path in slot_root.rglob("*") if path.is_file()
                   and path.parent.name == "saves" and path.suffix.lower() == ".sav")
    slot_hashes = {path.name: fingerprint(path) for path in slots}
    if fresh:
        returned = Path(receipt["week2"]["path"]).resolve()
        if returned not in slots or fingerprint(returned) != receipt["week2"]["sha256"]:
            raise ValueError("Returned school save absent from this production profile")
    else:
        if (receipt["pid"] == first["pid"] or Path(receipt["loaded"]["path"]).resolve() != visible
                or receipt["loaded"]["sha256"] != first["week2"]["sha256"] or fingerprint(visible) != first["week2"]["sha256"]):
            raise ValueError("Restart did not load the exact player-owned save")
        returned = Path(receipt["returned"]["path"]).resolve()
        if not returned.is_relative_to(slot_root) or returned.suffix != ".chschool" or fingerprint(returned) != receipt["returned"]["sha256"]:
            raise ValueError("Could not authenticate the second return to school")
        campaign = json.loads(returned.read_bytes())
        if campaign["source_sha256"] != first["week2"]["sha256"] or [row["scene"] for row in campaign["rounds"]] != [2]:
            raise ValueError("School receipt does not descend from the first process's player save")
    environment = {"qualification_sha256": qualification["sha256"], "original_before_and_after": observed,
                   "game_exit": process.returncode, "profile": env["APPDATA"], "production_slots": slot_hashes,
                   "project": {name: fingerprint(project / name) for name in (
                       script, "verify_player_april.gd", "ui/game_entry.gd", "ui/player_sortie_battle.gd",
                       "sim/school_sortie_session.gd", "sim/school_native_campaign.gd")}}
    (run / (mode + "-environment.json")).write_text(json.dumps(environment, indent=2), encoding="utf8")
    with ZipFile(run / (mode + ".zip"), "x", ZIP_DEFLATED) as archive:
        for suffix in (".log", ".json", "-environment.json"):
            path = run / (mode + suffix)
            archive.write(path, path.name)
        for path in sorted(run.glob("*.png")):
            if (fresh and not path.name.startswith("second-")) or (not fresh and path.name.startswith("second-")):
                archive.write(path, path.name)
        archive.write(returned, "school-week2.SAV" if fresh else "school-week3.chschool")
    return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", type=Path)
    parser.add_argument("run")
    parser.add_argument("data", type=Path)
    parser.add_argument("mode", choices=["new", "resume"])
    args = parser.parse_args()
    stage = args.stage.resolve()
    run = (stage / args.run).resolve()
    try:
        sys.exit(capture(stage, run, args.data.resolve(), args.mode))
    except Exception:
        if run.parent == stage and run.is_dir() and run.name.startswith("campaign-"):
            (run / (args.mode + "-failure.txt")).write_text(traceback.format_exc(), encoding="utf8")
        raise
