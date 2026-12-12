"""In-guest input replay. No original memory writes, time overrides or network sessions."""
from pathlib import Path
import gzip
import json
import shutil
import struct
import subprocess
import sys
import threading
import time
import traceback
from mechanism_native_replay import sample, sha

STAGE = Path('C:/ChaomofaWorker/MechanismReview7')
SOURCE = STAGE.parent/'project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT'
FINALE = 'e49a6ee351fa4f52a8a70fe9e9f6703d5d2a38507dbcfd39a23ac5ca4d5ef316'


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def visit(game, route, folder, errors):
    log = route['game']
    def checked():
        require(not errors and game.foreground() and game.k.GetProcessId(game.handle)==route['pid'],
                'sampling or foreground')
        return game.selector()
    def click(pt):
        route['inputs'].append([checked(),list(pt)])
        game.click(pt)
    def space():
        route['inputs'].append([checked(),'space'])
        game.u.keybd_event(32,0x39,0,0)
        try:
            time.sleep(.07)
        finally:
            game.u.keybd_event(32,0x39,2,0)
        time.sleep(.095)
    def go(old,new,*points):
        until = time.monotonic()+24
        while checked()==old and time.monotonic()<until:
            time.sleep(.95)
            for pt in points:
                if checked()==old:
                    click(pt)
                    time.sleep(.7)
        require(checked()==new, [old,new,game.selector()])
        log['screens'].append(new)
        time.sleep(2.5)
    time.sleep(2)
    go(0,1,(502,378))
    if not folder.name.startswith('long'):
        go(1,3,(474,540))
        go(3,1,(511,444))
        go(1,14,(474,506))
        go(14,1,(564,414))
    go(1,13,(313,539))
    go(13,9,(283,196),(400,640))
    log['school_date'] = list(struct.unpack('<hh',game.read(0x7a528e,4)))
    require(log['school_date']==[15,4],'wrong save')
    log['post'] = []
    log['schedule'] = game.read(0x7a528e,12).hex()
    click((374,57))
    time.sleep(1.3)
    if checked()==9:
        click((456,404))
    extended = folder.name.startswith('long')
    until = time.monotonic()+(1850 if extended else 570)
    deployed = False
    last_press = 0
    start = time.monotonic()
    while time.monotonic()<until:
        sel = checked()
        if not log['post'] or log['post'][-1]!=sel:
            log['post'].append(sel)
            start = time.monotonic()
        elapsed = time.monotonic()-start
        if sel==9 and len(log['post'])>1:
            time.sleep(2)
            log['returned'] = list(struct.unpack('<hh',game.read(0x7a528e,4)))
            return
        if (folder/'stop.txt').exists():
            log['stopped'] = sel
            return
        if extended and sel==16 and not deployed and elapsed>16:
            ptr = game.word(0x7a49f4)
            require(ptr and game.word(ptr)==0x59a430 and
                    game.word(0x7f4488)&65535==45,'last week tactics')
            game.ctrl = ptr+0x190
            clock = game.clock()
            if not clock and time.monotonic()-last_press>2:
                click((512,487))
                last_press = time.monotonic()
            elif 15<clock<3600:
                march(game,route,checked)
                deployed = True
            time.sleep(.24)
        elif sel==11 and elapsed>1.5:
            click((520,727))
            time.sleep(.95)
        elif sel==12 and elapsed>1.5:
            click((871,746) if int(elapsed*2)%5==0 else (702,487))
            time.sleep(.21)
        elif sel==6 or (sel==16 and elapsed<16):
            space()
        elif sel==18 and elapsed>12:
            click((513,386))
            time.sleep(2)
        else:
            time.sleep(.25)
    log['timeout'] = checked()


def march(game,route,checked):
    """Repeat the recorded last-week box selection and minimap order."""
    require(checked()==16,'tactics only')
    start,end = (75,92),(583,513)
    game.move(start)
    game.u.mouse_event(2,0,0,0,0)
    try:
        for i in range(1,12):
            game.move(tuple(x+(y-x)*i//11 for x,y in zip(start,end)))
            time.sleep(.045)
    finally:
        game.u.mouse_event(4,0,0,0,0)
    time.sleep(.38)
    count = sum(game.read(game.ctrl+0x80aec+0x520*i+0x28c,1)==b'\1' for i in range(20))
    route['inputs'].append([16,'drag',list(start),list(end),count,game.clock()])
    if count:
        for p,right in [((480,667),False),((812,635),False),((400,303),True)]:
            require(checked()==16,'tactics only')
            game.click(p,right)
            route['inputs'].append([16,list(p),right])
            time.sleep(.55)
        game.move((720,400))


def run(folder):
    sys.path.insert(0,str(STAGE.parent/'project'))
    from devtools.native_input_isolation import require_qualified_guest
    q = require_qualified_guest()
    from tools.school_startup_lifetime import frozen, threads
    from capture_player_april import installation
    from compare_sortie_native import Game, GAME, wait_for
    exe = SOURCE/'CROSS HERMIT.EXE'
    save = STAGE/'last.sav'
    require(sha(exe.read_bytes())==GAME and sha(save.read_bytes())==FINALE,'image or save')
    game = Game(exe)
    require(game.k.GetACP()==950,'guest locale')
    tasks = subprocess.check_output(['tasklist.exe','/fo','csv','/nh'],creationflags=subprocess.CREATE_NO_WINDOW)
    require(b'cross hermit.exe' not in tasks.lower(),'already running')
    slot = SOURCE/'SAVEDATA/FinalWeekReview7.SAV'
    targets = json.loads((STAGE/'targets.json').read_bytes())
    route = dict(qualification=q['sha256'],exe=GAME,save=FINALE,errors=[],stable=0,unstable=0,
                 states=[],frames=[],inputs=[],complete=False,
                 game=dict(save_sha256=FINALE,before=installation(SOURCE),screens=[]))
    if folder.name.startswith('long'):
        targets['final_week'] = True
    def worker():
        try:
            sample(game,route,stop,targets,frozen,threads,folder/'status.json')
        except Exception:
            route['errors'].append(traceback.format_exc())
    stop,proc,thread = threading.Event(),None,None
    with slot.open('xb') as dest, save.open('rb') as src:
        shutil.copyfileobj(src,dest)
    try:
        proc = subprocess.Popen([exe],cwd=SOURCE)
        wait_for(lambda:game.foreground() and game.selector()==0,50)
        route['launcher'] = proc.pid
        route['pid'] = game.k.GetProcessId(game.handle)
        require(route['pid'] and sha(game.read(0x401000,0x191000))==
                'cacd0c0b1675941bb7f17eb3aba9b17c3bb8d8b7671758764c4a1f5edb1c13fb','original code')
        thread = threading.Thread(target=worker)
        thread.start()
        visit(game,route,folder,route['errors'])
        route['complete'] = 'returned' in route['game']
    finally:
        stop.set()
        if thread:
            thread.join(8)
        if proc and proc.poll() is None:
            if game.foreground():
                game.u.PostMessageW(game.hwnd,0x10,0,0)
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                proc.terminate()
                proc.wait(timeout=12)
        if game.handle:
            game.k.CloseHandle(game.handle)
        require(slot.parent==SOURCE/'SAVEDATA' and sha(slot.read_bytes())==FINALE,'changed scratch slot')
        slot.unlink()
        route['game']['after'] = installation(SOURCE)
        data = gzip.compress(json.dumps(route,sort_keys=True,separators=(',',':')).encode(),mtime=0)
        require(len(data)<8*1024**2,'evidence size')
        with (folder/'native.gz').open('xb') as fp:
            fp.write(data)
        require(route['game']['before']==route['game']['after'],'installation')


if __name__=='__main__':
    require(Path(__file__).resolve().parent==STAGE and sys.argv[1].isalnum(),'qualified guest only')
    folder = STAGE/sys.argv[1]
    folder.mkdir()
    try:
        run(folder)
    except Exception:
        (folder/'error.txt').write_text(traceback.format_exc(),encoding='utf8')
        raise
    finally:
        (folder/'done.txt').write_text('done',encoding='utf8')
