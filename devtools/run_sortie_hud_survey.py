"""Run either edition's HUD survey inside the qualified, staged game VM."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import re
from zipfile import ZIP_DEFLATED, ZipFile

from observe_map01_gestures import FIRST, ROOT, observe


def capture_remake(stage, run):
    recipe = stage / "sortie_hud_survey.json"
    save = stage / "prebattle.sav"
    if hashlib.sha256(save.read_bytes()).hexdigest() != FIRST:
        raise ValueError("unexpected school slot")
    engine, = (stage / "engine").glob("*console.exe")
    game = ROOT / "project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT"
    env = os.environ.copy()
    for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP", "CROSS_HERMIT_SAVEDATA"):
        folder = run / "profile" / key
        folder.mkdir(parents=True)
        env[key] = str(folder)
    env.update(CROSS_HERMIT_DATA=str(game / "DATA"), DOTNET_ROOT=str(stage / "dotnet"))
    with (run / "engine.log").open("wb") as log:
        subprocess.run([engine, "--windowed", "--single-window", "--rendering-method",
                        "gl_compatibility", "--resolution", "1024x768", "--path", stage / "project",
                        "--script", "res://capture_sortie_hud_survey.gd", "--", save, recipe, run],
                       env=env, stdout=log, stderr=subprocess.STDOUT, check=True, timeout=300)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", type=Path)
    parser.add_argument("edition", choices=("original", "remake"))
    parser.add_argument("label", help="fresh capture name, e.g. hud-survey-original")
    args = parser.parse_args()
    stage = args.stage.resolve()
    if stage.parent != ROOT or not re.fullmatch(r"hud-survey-[a-zA-Z0-9-]+", args.label):
        parser.error("expected dedicated guest staging directory and a hud-survey-* label")
    sys.path.insert(0, str(ROOT / "project"))
    from devtools.native_input_isolation import require_qualified_guest
    require_qualified_guest()
    run = stage / args.label
    run.mkdir()
    source = "native" if args.edition == "original" else "remake"
    if args.edition == "original":
        observe(stage, run)
    else:
        capture_remake(stage, run)
    record = run / (source + ".json")
    if not json.loads(record.read_bytes())["completed"]:
        raise ValueError("incomplete capture")
    with ZipFile(run.with_suffix(".zip"), "x", ZIP_DEFLATED) as archive:
        frames, seen = {}, {}
        for file in sorted(run.glob("*.png")):
            data = file.read_bytes()
            digest = hashlib.sha256(data).digest()
            if digest not in seen:
                archive.writestr(file.name, data)
                seen[digest] = file.name
            frames[file.name] = seen[digest]
        archive.writestr("frames.json", json.dumps(frames, separators=(",", ":")))
        archive.write(record, record.name)


if __name__ == "__main__":
    main()
