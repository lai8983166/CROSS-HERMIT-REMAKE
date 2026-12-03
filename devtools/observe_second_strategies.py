"""Read MAP02's per-student strategy bytes after real HUD clicks in the isolated guest."""
import csv
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import time
import traceback
from zipfile import ZIP_DEFLATED, ZipFile

from compare_sortie_native import screenshot
from observe_second_rally import GAME, RETURNED, ROOT, Game, enter, wait_for


def observe_strategies(game,report):
    def modes():
        return [game.read(game.ctrl+0xd0c2c+176*i+0x9f,1)[0] for i in range(3)]
    report["initial"] = modes()
    game.click((26,172))
    wait_for(lambda:[game.unit(i)["selected"] for i in range(3)]==[0,0,1],4)
    def inspected():
        owner=game.word(game.ctrl+0x108b60)
        return game.word(game.ctrl+0x108b50)==1 and owner and game.word(owner+0x258)==game.ctrl+0xd0c2c+2*176
    wait_for(inspected,6)
    time.sleep(.45)
    for mode in (0,1,2,3,3,2):
        expected = modes()[:2]+[mode]
        game.click(([480,518,556,594][mode],667))
        time.sleep(.40)
        report["last_click"] = dict(mode=mode,clock=game.clock(),modes=modes(),selection=[game.unit(i)["selected"] for i in range(3)])
        wait_for(lambda:modes()==expected,4)
        report["observations"].append(dict(clicked=mode,modes=modes(),clock=game.clock()))
    game.drag_party()
    game.click((594,667))
    wait_for(lambda:modes()==[3,3,3],4)
    report["group"] = modes()


def observe(stage, run, exercise=observe_strategies, *, early=False):
    sys.path[:0] = [str(stage), str(ROOT / "project")]
    from capture_player_april import installation
    from devtools.native_input_isolation import require_qualified_guest
    require_qualified_guest()
    source = ROOT / "project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT"
    exe = source / "CROSS HERMIT.EXE"
    save = stage / "returned.sav"
    assert hashlib.sha256(save.read_bytes()).hexdigest() == RETURNED
    assert hashlib.sha256(exe.read_bytes()).hexdigest() == GAME
    tasks = subprocess.check_output(["tasklist.exe","/fo","csv","/nh"], creationflags=subprocess.CREATE_NO_WINDOW)
    assert all(not row or row[0].lower()!=exe.name.lower() for row in csv.reader(tasks.decode("mbcs","replace").splitlines()))
    slot = source / "SAVEDATA/FirstWeekStrategyProbe.SAV"
    report = dict(screens=[], save_sha256=RETURNED, before=installation(source), observations=[])
    game = Game(exe)
    proc = None
    with slot.open("xb") as dest, save.open("rb") as src: shutil.copyfileobj(src,dest)
    try:
        proc = subprocess.Popen([exe],cwd=source)
        enter(game,report,early=early)
        exercise(game,report)
        report["completed"] = True
    except Exception:
        if game.foreground(): screenshot(run/"first-failure.png",(0,596,1024,172))
        raise
    finally:
        if proc:
            if game.foreground():game.u.PostMessageW(game.hwnd,0x10,0,0)
            try:proc.wait(timeout=10)
            except subprocess.TimeoutExpired:proc.terminate();proc.wait(timeout=12)
        if game.handle:game.k.CloseHandle(game.handle)
        assert hashlib.sha256(slot.read_bytes()).hexdigest()==RETURNED
        slot.unlink()
        report["after"]=installation(source)
        (run/"report.json").write_text(json.dumps(report),encoding="utf8")
        assert report["before"]==report["after"]


if __name__=="__main__":
    stage=Path(sys.argv[1]).resolve()
    label=sys.argv[2]
    assert stage.parent==ROOT and label.isalnum()
    run=stage/label
    run.mkdir()
    try:
        if sys.argv[3:]==["skills"]:
            from observe_second_skills import observe_skills
            observe(stage,run,observe_skills)
        else:observe(stage,run)
    except Exception:
        (run/"error.txt").write_text(traceback.format_exc(),encoding="utf8")
        raise
    finally:
        with ZipFile(stage/(label+".zip"),"x",ZIP_DEFLATED) as archive:
            for file in run.iterdir():archive.write(file,file.name)
