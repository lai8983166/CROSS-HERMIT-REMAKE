"""Guest-only original MAP02 replay, using the existing qualified save and normal route."""
from collections import Counter
from pathlib import Path
import gzip
import hashlib
import json
import struct
import sys
import threading
import time
import traceback


def sha(data):
    return hashlib.sha256(data).hexdigest()


def word(data, i):
    return struct.unpack_from('<I', data, i)[0]


def sample(game, route, stop, targets, frozen, threads, status):
    """Capture linked native returns. No code writes, callback injection or clock edits."""
    import ctypes as C
    from ctypes import wintypes as W
    pid = W.DWORD()
    main_tid = game.u.GetWindowThreadProcessId(game.hwnd, C.byref(pid))
    if not pid.value or game.k.GetProcessId(game.handle)!=pid.value:
        raise ValueError('Unexpected foreground owner')
    route['pid'] = pid.value
    route['main_tid'] = main_tid
    route['text'] = sha(game.read(0x401000,0x191000))
    route['slots'] = [[va,game.word(va)] for va in targets['slots']]
    before,seen = None,set()
    captured = set(targets['returns'])
    codes = set(targets['pcs'])
    started = time.monotonic()
    late = targets.get('final_week') is True
    for index in range(32000 if late else 15000):
        slow = late and route['states'] and route['states'][-1][2][0]==16
        if stop.wait(.24 if slow else .045):
            return
        if time.monotonic()-started>(1980 if late else 685):
            raise TimeoutError('native sampling deadline')
        main = game.word(0x7a4a00)
        if not main:
            continue
        group = []
        try:
            manager = game.read(main+0x64,256)
            for bucket in range(32):
                obj = word(manager,bucket*8)
                while obj:
                    if not 0x10000<=obj<0x80000000 or len(group)>=32:
                        raise OSError('registration changing')
                    raw = game.read(obj,48)
                    if word(raw,8)!=main+0x64:
                        raise OSError('owner changing')
                    vt = word(raw,0)
                    group.append([bucket,obj,raw.hex(),game.read(vt,8).hex()])
                    obj = word(raw,12)
        except OSError:
            route['unstable'] += 1
            continue
        ids = {word(bytes.fromhex(r[2]),36) for r in group}
        ids.add(main_tid)
        active = [t for t in threads(pid.value) if t in ids]
        if not active:
            continue
        with frozen(game.handle,pid.value,active) as frames:
            if (game.word(0x7a4a00)!=main or game.read(main+0x64,256)!=manager or
                    any(game.read(obj,48).hex()!=raw for _,obj,raw,_ in group)):
                route['unstable'] += 1
                continue
            selector = game.word(main+48)
            date = list(struct.unpack('<hh',game.read(0x7a528e,4)))
            frame = [selector,date,game.word(0x7e0f04),game.word(0x7a49f4),game.word(0x7f4488)&65535,
                     *struct.unpack('<hh',game.read(0x7a5296,4)),game.word(main+0x2c)]
        ms = round((time.monotonic()-started)*1000)
        key = (str(frame[:3]+frame[5:]),tuple((b,p,h[:8],h[72:80]) for b,p,h,_ in group))
        if key!=before:
            if len(route['states'])>=600:
                raise ValueError('state bound')
            route['states'].append([index,ms,frame,main,group,manager.hex()])
            before = key
            status.write_text(json.dumps([index,ms,frame]),encoding='utf8')
        state = len(route['states'])-1
        route['stable'] += 1
        for f in frames:
            usable = []
            bp = f['EBP']
            for item in f['chain']:
                if (item['bp']!=bp or not f['ESP']<=bp<f['ESP']+0x100000 or
                        not bp<item['saved_bp']<bp+0x100000):
                    break
                usable.append([bp,item['saved_bp'],item['return_va']])
                bp=item['saved_bp']
            marks = {(state,f['tid'],v[2],usable[i-1][2] if i else 0)
                     for i,v in enumerate(usable) if v[2] in captured}
            if f['EIP'] in codes:
                marks.add((state,f['tid'],0,f['EIP']))
            if not marks-seen:
                continue
            seen.update(marks)
            if len(route['frames'])>=3500:
                raise ValueError('witness bound')
            route['frames'].append([state,index,ms,f['tid'],f['context_hex'],usable])
    raise TimeoutError('sampling limit')


def finish(game,report,game_log):
    # Results, weekly growth, ADV, workroom and return. No saving.
    deadline = time.monotonic()+365
    clicks = Counter()
    report['post'] = []
    while time.monotonic()<deadline:
        sel = game.selector()
        if not report['post'] or report['post'][-1]!=sel:
            report['post'].append(sel)
        if sel==9:
            time.sleep(1)
            report['returned'] = list(struct.unpack('<hh',game.read(0x7a528e,4)))
            return
        if sel==11 and clicks[sel]<6:
            game.click((520,727))
            time.sleep(1)
        elif sel==12 and clicks[sel]<175:
            game.click((871,746) if clicks[sel]%6==5 else (702,487))
        elif sel==6 and clicks[sel]<925:
            if not game.foreground():
                raise ValueError('guest lost foreground')
            report.setdefault('space',[]).append(len(game_log))
            game.u.keybd_event(32,0x39,0,0)
            try:
                time.sleep(.09)
            finally:
                game.u.keybd_event(32,0x39,2,0)
        elif sel==8 and clicks[sel]<6:
            game.click((914,740))
            time.sleep(.8)
        clicks[sel] += 1
        time.sleep(.13)
    raise TimeoutError('return route '+str(report['post']))


def run(stage,folder):
    sys.path[:0] = [str(stage),str(stage.parent/'project')]
    from devtools.native_input_isolation import require_qualified_guest
    qualification = require_qualified_guest()
    import observe_second_strategies as strategy
    import observe_second_result as result
    from tools.school_startup_lifetime import frozen, threads
    if stage.parent!=strategy.ROOT or not __debug__:
        raise ValueError('guest location or disabled checks')
    targets = json.loads((stage/'targets.json').read_bytes())
    route = dict(qualification=qualification['sha256'],exe=strategy.GAME,save=strategy.RETURNED,
                 stable=0,unstable=0,states=[],frames=[],inputs=[],complete=False)
    stop,errors = threading.Event(),[]
    sample_thread = None
    class Observed(strategy.Game):
        def foreground(self):
            nonlocal sample_thread
            ok = super().foreground()
            if ok and sample_thread is None:
                if self.k.GetACP()!=950:
                    raise ValueError('requires qualified Big5 guest')
                def worker():
                    try:
                        sample(self,route,stop,targets,frozen,threads,folder/'status.json')
                    except Exception:
                        errors.append(traceback.format_exc())
                sample_thread = threading.Thread(target=worker)
                sample_thread.start()
            return ok

        def click(self,pt,right=False):
            route['inputs'].append([self.selector(),list(pt),right])
            super().click(pt,right)

    def exercise(game,report):
        try:
            if errors:
                raise ValueError(errors[0])
            result.march(game,report,folder)
            finish(game,report,route['inputs'])
        finally:
            stop.set()
            if sample_thread:
                sample_thread.join(6)
    strategy.Game = Observed
    try:
        strategy.observe(stage,folder,exercise)
        route['complete'] = True
    finally:
        stop.set()
        if sample_thread:
            sample_thread.join(6)
        route['errors'] = errors
        if (folder/'report.json').exists():
            route['game'] = json.loads((folder/'report.json').read_bytes())
        data = gzip.compress(json.dumps(route,sort_keys=True,separators=(',',':')).encode(),mtime=0)
        if len(data)>8*1024**2:
            raise ValueError('evidence size limit')
        with (folder/'native.gz').open('xb') as fp:
            fp.write(data)
    if errors:
        raise ValueError(errors[0])


if __name__=='__main__':
    stage = Path(__file__).resolve().parent
    if stage!=Path('C:/ChaomofaWorker/MechanismReview6') or not sys.argv[1].isalnum():
        raise ValueError('guest staging directory only')
    folder = stage/sys.argv[1]
    folder.mkdir()
    try:
        run(stage,folder)
    except Exception:
        (folder/'error.txt').write_text(traceback.format_exc(),encoding='utf8')
        raise
    finally:
        (folder/'done.txt').write_text('done',encoding='utf8')
