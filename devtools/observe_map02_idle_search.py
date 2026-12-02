"""Observe MAP02 while the player issues no orders, from a hashed school save in the isolated guest."""
import csv
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import time
from zipfile import ZIP_DEFLATED, ZipFile

from compare_sortie_native import GAME, ROOT, Game
from observe_second_rally import enter


def sample(game):
    clock = game.clock()
    records = game.read(game.ctrl + 0xd0c2c, 250 * 176)
    work = game.read(game.ctrl + 0x80aec, 250 * 0x520)
    rows = []
    for slot in range(250):
        j, k = slot * 176, slot * 0x520
        role, = struct.unpack_from("<H", records, j + 2)
        if role in (0, 65535) or not records[j + 15]:
            continue
        rows.append([slot, role, records[j + 15], *work[k+0x4e7:k+0x4e9],
                     struct.unpack_from("<h", work, k+0x4ee)[0], work[k+0x290], work[k+0x293],
                     work[k+0x2b8], work[k+0x2bc], work[k+0x2bd],
                     struct.unpack_from("<h", work, k+0x2d4)[0],
                     *struct.unpack_from("<4H", records, j+0x16)])
    return {"clock":clock, "through":game.clock(), "actors":rows}


def observe(stage, archive, saved, digest):
    sys.path[:0] = [str(stage), str(ROOT / "project")]
    from capture_player_april import installation
    from devtools.native_input_isolation import require_qualified_guest
    qualified = require_qualified_guest()
    game_dir = ROOT / "project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT"
    exe = game_dir / "CROSS HERMIT.EXE"
    slot = game_dir / "SAVEDATA/MapTwoIdleObservation.SAV"
    assert stage.parent == ROOT and saved.is_relative_to(stage) and hashlib.sha256(saved.read_bytes()).hexdigest() == digest
    assert hashlib.sha256(exe.read_bytes()).hexdigest() == GAME and not slot.exists() and not archive.exists()
    tasks = subprocess.check_output(["tasklist.exe","/fo","csv","/nh"],creationflags=subprocess.CREATE_NO_WINDOW)
    assert all(row[0].casefold()!=exe.name.casefold() for row in csv.reader(tasks.decode("mbcs","replace").splitlines()) if row)
    report = {"save_sha256":digest, "original_sha256":GAME, "qualification":qualified["sha256"],
              "before":installation(game_dir), "screens":[], "samples":[],
              "columns":["slot","role","state","x","y","attack_target","action","phase","scan_interval_lo","search_mode","priority","scan_age","record16","record18","record1a","record1c"]}
    game = Game(exe)
    proc = None
    try:
        with slot.open("xb") as target, saved.open("rb") as source:
            shutil.copyfileobj(source, target)
        proc = subprocess.Popen([exe], cwd=game_dir)
        enter(game, report)
        start = time.monotonic()
        for clock in [0,60,120,300,600,1000,1550,1600]:
            while game.clock()<clock:
                if time.monotonic()-start>95 or game.selector()!=16:
                    raise RuntimeError("Original left the battlefield before the final clock")
                time.sleep(.005)
            report["samples"].append(sample(game))
        report["completed"] = True
    finally:
        if proc:
            if game.foreground():
                game.u.PostMessageW(game.hwnd,0x10,0,0)
            try: proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                proc.terminate()
                proc.wait(timeout=12)
        if game.handle: game.k.CloseHandle(game.handle)
        if slot.exists():
            assert hashlib.sha256(slot.read_bytes()).hexdigest()==digest
            slot.unlink()
        report["after"]=installation(game_dir)
        with ZipFile(archive,"x",ZIP_DEFLATED) as z:
            z.writestr("report.json",json.dumps(report,separators=(",",":")))
        assert report["before"]==report["after"]


if __name__=="__main__":
    stage=Path(sys.argv[1]).resolve()
    label=sys.argv[2]
    assert label.isalnum()
    observe(stage,stage/(label+".zip"),Path(sys.argv[3]).resolve(),sys.argv[4])
