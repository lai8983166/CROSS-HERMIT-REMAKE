"""Run in the qualified Windows guest, against its staged April project and empty profile."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile

from devtools.native_input_isolation import require_qualified_guest


def sha(data):
    return hashlib.sha256(data).hexdigest()


def installation(game):
    files = {p.name: [p.stat().st_size, sha(p.read_bytes())] for p in (game / "SAVEDATA").iterdir() if p.is_file()}
    return {"original_saves": len(files), "original_saves_sha256": sha(json.dumps(files, sort_keys=True).encode()),
            "options_sha256": sha(next(game.rglob("OPTION.BIN")).read_bytes())}


def capture(stage, data):
    qualification = require_qualified_guest()
    project = stage / "project"
    engine = next((stage / "engine").glob("*console.exe"))
    verifier = project / "verify.gd"
    if (stage / "profile").exists() or (stage / "proof.zip").exists() or (stage / "external-empty").exists():
        raise ValueError("Start with a fresh guest capture directory")
    env = os.environ.copy()
    for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
        path = stage / "profile" / key
        path.mkdir(parents=True)
        env[key] = str(path)
    env.update(DOTNET_ROOT=str(stage / "dotnet"), CROSS_HERMIT_DATA=str(data),
               CROSS_HERMIT_SAVEDATA=str(stage / "external-empty"), APRIL_PROOF=str(stage))
    storage = installation(data.parent)
    paths = [*project.glob("ui/player_*.gd"), project / "ui/game_entry.gd", verifier]
    for name in ("school_one_battle", "school_sortie_session", "school_native_return", "school_native_campaign",
                 "player_april_return", "school_ybc_player", "school_cycle_session"):
        paths.append(project / "sim" / (name + ".gd"))
    identities = {p.relative_to(project).as_posix(): sha(p.read_bytes().replace(b"\r\n", b"\n")) for p in paths}
    for mode in ("new", "resume", "resume-first"):
        log = stage / (mode + ".log")
        with log.open("xb") as output:
            subprocess.run([engine, "--fullscreen", "--rendering-method", "gl_compatibility", "--path", project,
                            "--script", "res://verify.gd", "--", mode], stdout=output, stderr=subprocess.STDOUT,
                           env=env, timeout=900, check=True)
        if b"ERROR:" in log.read_bytes():
            raise ValueError(f"Engine error in {log}")
    if installation(data.parent) != storage:
        raise ValueError("Original installation changed during capture")
    storage.update(qualification_sha256=qualification["sha256"], scripts_lf_sha256=identities)
    (stage / "run-environment.json").write_text(json.dumps(storage), encoding="utf8")
    with ZipFile(stage / "proof.zip", "x", ZIP_DEFLATED) as archive:
        for pattern in ("*.log", "*.json", "*.png", "*.SAV"):
            for file in sorted(stage.glob(pattern)):
                archive.write(file, file.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", type=Path, help="Directory containing project/verify.gd, engine and dotnet")
    parser.add_argument("data", type=Path, help="Original DATA directory in the guest")
    args = parser.parse_args()
    capture(args.stage.resolve(), args.data.resolve())
