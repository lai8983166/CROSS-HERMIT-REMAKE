"""Original MAP02 same-save group command and occupied-cell observation in the qualified guest."""
import csv
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import time
import traceback
from zipfile import ZipFile, ZIP_DEFLATED

from compare_sortie_native import GAME, ROOT, Game, screenshot, wait_for

RETURNED = "a013b440046834c6693c8cb5be0217359da1a2558a7e7751e8da9bbdacbd4c7d"


def enter(game, report, *, early=False):
    wait_for(lambda: game.foreground() and game.selector() == 0, 55)
    time.sleep(2)
    for old,new,points in ((0,1,[(502,378)]),(1,13,[(313,539)]),(13,9,[(283,196),(400,640)]),(9,16,[(374,57),(456,404)])):
        deadline=time.monotonic()+38
        while game.selector()==old and time.monotonic()<deadline:
            time.sleep(.8)
            for point in points:
                if game.selector()==old:
                    game.click(point)
                    time.sleep(.55)
        wait_for(lambda:game.selector()==new,6)
        report['screens'].append(new)
        if new==9:
            report['school_date']=list(struct.unpack('<hh',game.read(0x7a528e,4)))
            assert report['school_date']==[4,2]
    def ready():
        task=game.word(0x7a49f4)
        if task and game.word(task)==0x59a430:
            game.ctrl=task+0x190
            return game.read(0x7f4488,2)==b'\x02\x00'
    wait_for(ready,25)
    if early:
        # Uninitialized clocks can still contain the debug fill CDCDCDCD.
        for _ in range(120):
            for point in ((702,487),(512,336)):
                if 0 < game.clock() < 1600: return
                game.click(point)
                time.sleep(.12)
        raise TimeoutError("opening clock")
    def active():
        clock=game.clock()
        time.sleep(.14)
        if clock and game.clock()>clock: return True
        game.click((702,487))
        game.click((512,336))
    wait_for(active,100)


def observe(stage, run):
    sys.path[:0]=[str(stage),str(ROOT/'project')]
    from capture_player_april import installation
    from devtools.native_input_isolation import require_qualified_guest
    qual=require_qualified_guest()
    source=ROOT/'project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT'
    exe=source/'CROSS HERMIT.EXE'
    slot=source/'SAVEDATA/FirstWeekStrategyProbe.SAV'
    snapshot=stage/'returned.sav'
    assert hashlib.sha256(snapshot.read_bytes()).hexdigest()==RETURNED
    assert hashlib.sha256(exe.read_bytes()).hexdigest()==GAME
    assert not slot.exists()
    rows=subprocess.check_output(["tasklist.exe","/fo","csv","/nh"],creationflags=subprocess.CREATE_NO_WINDOW)
    if any(r and r[0].lower()==exe.name.lower() for r in csv.reader(rows.decode("mbcs","replace").splitlines())):raise RuntimeError("Original game already running")
    game=Game(exe)
    report=dict(save_sha256=RETURNED,before=installation(source),qualified=bool(qual),screens=[],snapshots={})
    proc=None
    def sample(label):
        report['snapshots'][label]=dict(clock=game.clock(),camera=game.camera(),
            units=[game.unit(slot_id) for slot_id in range(3)],
            allocator=game.read(game.ctrl+0x3d68+0x263c4,1)[0])
    def order(cell):
        point=game.screen((cell[0]*32+16,cell[1]*16+8))
        assert 55<=point[0]<1024 and 30<point[1]<600,point
        game.move(point)
        time.sleep(.06)
        selected=[i for i in range(3) if game.unit(i)['selected']]
        before=game.clock()
        game.u.mouse_event(8,0,0,0,0)
        consumed=None
        stop=time.monotonic()+.085
        try:
            while time.monotonic()<stop:
                if consumed is None and any(game.unit(i)['request']==[cell[0]*32+16,cell[1]*16+8] for i in selected):
                    consumed=game.clock()
                time.sleep(.002)
        finally:game.u.mouse_event(16,0,0,0,0)
        report.setdefault('orders',[]).append(dict(cell=list(cell),before=before,consumed=consumed,after=game.clock(),selected=selected))
    def select(portrait):
        game.click((26,56+57*portrait))
        wait_for(lambda:[game.unit(i)['selected'] for i in range(3)]==[int(i==portrait) for i in range(3)],3)
    with slot.open('xb') as out, snapshot.open('rb') as src: shutil.copyfileobj(src,out)
    try:
        proc=subprocess.Popen([exe],cwd=source)
        enter(game,report)
        sample('active')
        left,top,w,h=struct.unpack('<4i',game.read(0x7a2970,16))
        x,y=game.unit(0)['cell']
        game.click((left+int((x+.5)*w/96),top+int((y+.5)*h/144)))
        time.sleep(.65)
        game.drag_party()
        sample('selected')
        order((92,18))
        wait_for(lambda:game.unit(0)['feet']!=report['snapshots']['selected']['units'][0]['feet'],5)
        select(1)
        order((90,15))
        time.sleep(.18)
        order((90,16))
        time.sleep(.25)
        sample('redirect')
        # Box the three occupied portraits. Coordinates are in the original client.
        game.move((44,188))
        game.u.mouse_event(2,0,0,0,0)
        try:
            for i in range(1,11):
                game.move((44-4*i,188-15*i))
                time.sleep(.035)
        finally: game.u.mouse_event(4,0,0,0,0)
        wait_for(lambda:all(game.unit(i)['selected'] for i in range(3)),3)
        sample('before-rally')
        order((90,17))
        time.sleep(.18)
        sample('after-rally')
        game.settle()
        sample('settled')
        rows=report['snapshots']['settled']['units']
        assert len({tuple(r['cell']) for r in rows})==3 and any(r['cell']==[90,17] for r in rows),rows
        report['completed']=True
    except Exception:
        if proc and game.foreground():
            screenshot(run/'first-failure.png',(0,0,1024,768))
        raise
    finally:
        if proc:
            if game.foreground():game.u.PostMessageW(game.hwnd,0x10,0,0)
            try: proc.wait(timeout=10)
            except subprocess.TimeoutExpired:proc.terminate();proc.wait(timeout=12)
        if game.handle:game.k.CloseHandle(game.handle)
        assert hashlib.sha256(slot.read_bytes()).hexdigest()==RETURNED
        slot.unlink()
        report['after']=installation(source)
        (run/'report.json').write_text(json.dumps(report,ensure_ascii=False),encoding='utf8')
        assert report['after']==report['before']


if __name__=='__main__':
    stage=Path(sys.argv[1]).resolve()
    label=sys.argv[2]
    assert stage.parent==ROOT and label.isalnum()
    run=stage/label
    run.mkdir()
    try:observe(stage,run)
    except Exception:
        (run/'error.txt').write_text(traceback.format_exc(),encoding='utf8')
        raise
    finally:
        with ZipFile(stage/(label+'.zip'),'x',ZIP_DEFLATED) as z:
            for file in run.iterdir(): z.write(file,file.name)
