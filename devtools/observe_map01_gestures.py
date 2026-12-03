"""Observe genuine MAP01 mouse gestures in the isolated Windows guest, using the fixed April save."""
import ctypes as C
from ctypes import wintypes as W
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import time
import traceback
import zlib
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path("C:/ChaomofaWorker")
FIRST = "f933414d2be1d2ab575480e760986283cc8906742f34293c379f4b50583a0e96"
GAME = "030dca584a3a0b20751a72609f7acc823e8d79d820cebf1fcde8be6a791a9df7"
FACILITIES = range(244, 250)


def screenshot(path, rect):
    x, y, w, h = rect
    u, g = C.windll.user32, C.windll.gdi32
    u.GetDC.restype = g.CreateCompatibleDC.restype = g.CreateDIBSection.restype = g.SelectObject.restype = W.HANDLE
    info = struct.pack("<IiiHHIIiiII", 40, w, -h, 1, 32, 0, 4*w*h, 0, 0, 0, 0)
    bits = C.c_void_p()
    dc = W.HANDLE(u.GetDC(None))
    mem = W.HANDLE(g.CreateCompatibleDC(dc))
    bmp = W.HANDLE(g.CreateDIBSection(dc, info, 0, C.byref(bits), None, 0))
    old = W.HANDLE(g.SelectObject(mem, bmp))
    try:
        if not g.BitBlt(mem, 0, 0, w, h, dc, x, y, 0xCC0020):
            raise C.WinError()
        g.GdiFlush()
        raw = C.string_at(bits, w*h*4)
        rgb = bytearray(w*h*3)
        rgb[::3], rgb[1::3], rgb[2::3] = raw[2::4], raw[1::4], raw[::4]
        def chunk(tag, payload):
            return struct.pack(">I", len(payload))+tag+payload+struct.pack(">I", zlib.crc32(tag+payload))
        rows = b"".join(b"\0"+rgb[i:i+w*3] for i in range(0, len(rgb), w*3))
        path.write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR", struct.pack(">IIBBBBB", w,h,8,2,0,0,0))+
                         chunk(b"IDAT", zlib.compress(rows, 6))+chunk(b"IEND", b""))
    finally:
        g.SelectObject(mem, old)
        g.DeleteObject(bmp)
        g.DeleteDC(mem)
        u.ReleaseDC(None, dc)


def wait_for(test, timeout):
    end = time.monotonic()+timeout
    while time.monotonic() < end:
        if test():
            return
        time.sleep(.08)
    raise TimeoutError(test.__name__)


def observe(stage, run):
    sys.path[:0] = [str(stage), str(ROOT/"project")]
    from devtools.native_input_isolation import require_qualified_guest
    from capture_player_april import installation
    qualified = require_qualified_guest()
    source = ROOT/"project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT"
    exe = source/"CROSS HERMIT.EXE"
    slot = source/"SAVEDATA/FirstWeekStrategyProbe.SAV"
    assert hashlib.sha256(exe.read_bytes()).hexdigest() == GAME
    saved = stage/"prebattle.sav"
    assert hashlib.sha256(saved.read_bytes()).hexdigest() == FIRST
    before = installation(source)
    u, k = C.windll.user32, C.windll.kernel32
    u.SetProcessDPIAware()
    k.OpenProcess.restype = W.HANDLE
    report = {"original_sha256":GAME, "save_sha256":FIRST, "qualification":qualified["sha256"], "guest_acp":k.GetACP(), "before":before}
    def persist():
        (run/"native.json").write_text(json.dumps(report, separators=(",",":")),encoding="utf8")
    sampler = None
    stop_sampling = None
    handles = {}
    own = []
    def fore():
        hwnd = u.GetForegroundWindow()
        pid = W.DWORD()
        u.GetWindowThreadProcessId(hwnd, C.byref(pid))
        if pid.value not in handles:
            h = W.HANDLE(k.OpenProcess(0x1010, False, pid.value))
            path, count = C.create_unicode_buffer(1024), W.DWORD(1024)
            if h and k.QueryFullProcessImageNameW(h, 0, path, C.byref(count)) and Path(path.value)==exe:
                handles[pid.value] = h
            elif h:
                k.CloseHandle(h)
        if pid.value in handles:
            own[:] = [hwnd, handles[pid.value]]
            return hwnd
        return None
    def read(addr, size):
        raw, n = C.create_string_buffer(size), C.c_size_t()
        if not k.ReadProcessMemory(own[1], C.c_void_p(addr), raw, size, C.byref(n)) or n.value != size:
            raise OSError(f"read {addr:x}")
        return raw.raw
    def word(addr): return int.from_bytes(read(addr,4),"little")
    def selector():
        main = word(0x7A4A00)
        return word(main+0x30) if main else None
    def move(x,y):
        assert fore() and (u.GetSystemMetrics(0),u.GetSystemMetrics(1))==(1024,768)
        assert 0<=x<1024 and 0<=y<768
        u.SetCursorPos(x,y)
    def click(x,y,right=False):
        move(x,y)
        time.sleep(.09)
        assert fore()
        u.mouse_event(8 if right else 2,0,0,0,0)
        try: time.sleep(.10)
        finally: u.mouse_event(16 if right else 4,0,0,0,0)
        time.sleep(.18)
    def transition(old, new, points, timeout=32):
        until = time.monotonic()+timeout
        while selector()==old and time.monotonic()<until:
            time.sleep(.65)
            for pt in points:
                if selector()==old: click(*pt)
                time.sleep(.48)
        wait_for(lambda:selector()==new, 5)
    def pic(label, rect):
        if run.name.startswith("rotor"):return
        assert fore()
        screenshot(run/(label+".png"), rect)
    import csv
    rows=subprocess.check_output(["tasklist.exe","/fo","csv","/nh"],creationflags=subprocess.CREATE_NO_WINDOW)
    assert all(row[0].lower()!=exe.name.lower() for row in csv.reader(rows.decode("mbcs","replace").splitlines()) if row)
    with slot.open("xb") as dest, saved.open("rb") as src:
        shutil.copyfileobj(src,dest)
    proc = None
    try:
        proc = subprocess.Popen([exe],cwd=source)
        wait_for(lambda:fore() and selector()==0, 50)
        time.sleep(2)
        transition(0,1,[(502,378)])
        time.sleep(2)
        transition(1,13,[(313,539)])
        transition(13,9,[(283,196),(400,640)])
        assert struct.unpack("<hh",read(0x7A528E,4))==(4,1) and struct.unpack("<3h",read(0x7A5210,6))==(3,4,9)
        transition(9,16,[(374,57),(456,404)])
        def controller():
            task=word(0x7A49F4)
            return task+0x190 if task and word(task)==0x59A430 else 0
        wait_for(lambda:controller() and struct.unpack("<H",read(0x7F4488,2))[0]==1, 20)
        ctrl=controller()
        def clock(): return word(ctrl+0x2E6F8)
        def running():
            start=clock()
            time.sleep(.14)
            return 0<start<clock()<20000
        deadline=time.monotonic()+120
        while not running() and time.monotonic()<deadline:
            click(702,487)
            click(512,336)
            time.sleep(.32)
        assert running()
        def camera(): return list(struct.unpack("<hh",read(ctrl+0x2A30E,4)))
        def cursor(): return list(struct.unpack("<BBhhh",read(ctrl+0x3098C,8)))
        def unit(slot_id):
            work=ctrl+0x80AEC+0x520*slot_id
            w=read(work,0x520)
            expected=ctrl+0xD0C2C+slot_id*176
            assert struct.unpack_from("<I",w,600)[0]==expected
            role=struct.unpack("<H",read(expected+2,2))[0]
            x,y=struct.unpack_from("<ii",w,0x2EC)
            xoff,yoff,rx,ry=struct.unpack("<4b",read(0x615E5C+w[0x502]*4,4))
            cx,cy=camera()
            return {"slot":slot_id,"role":role,"cell":list(w[1255:1257]),"pixel":[x>>16,y>>16],
                    "screen":[(x>>16)-cx+xoff,(y>>16)-cy+30+yoff],"hit":[xoff,yoff,rx,ry],
                    "selected":w[0x28c],"action":w[0x290],"target_slot":struct.unpack_from("<h",w,0x4ee)[0],
                    "target_cell":list(w[0x4f0:0x4f2]),"goal":list(struct.unpack_from("<hh",w,0x4d0)),
                    "direction":w[0x28a],"previous_direction":w[0x28b],"animation":struct.unpack_from("<h",w,0x54)[0],
                    "heading":struct.unpack_from("<h",w,0x4ec)[0]}
        def at_cell(cell):
            cx,cy=camera()
            return [cell[0]*32+16-cx,cell[1]*16+38-cy]
        def center(cell):
            l,t,w,h=struct.unpack("<4i",read(0x7A2970,16))
            click(l+int((cell[0]+.5)*w/64), t+int((cell[1]+.5)*h/96))
            move(700,500)
            time.sleep(.28)
        def log(label):
            report[label]={"clock":clock(),"camera":camera(),"cursor":cursor(),
                           "students":[unit(i) for i in range(3)]}
            persist()
        def around(point, span):
            w,h=span
            return (max(0,min(1024-w, point[0]-w//2)),max(0,min(768-h,point[1]-h//2)),w,h)
        def drag(a,b):
            move(*a)
            time.sleep(.12)
            u.mouse_event(2,0,0,0,0)
            try:
                for i in range(1,13):
                    move(a[0]+(b[0]-a[0])*i//12,a[1]+(b[1]-a[1])*i//12)
                    time.sleep(.035)
                pic("drag-held",around([(a[0]+b[0])//2,(a[1]+b[1])//2],(330,220)))
            finally:u.mouse_event(4,0,0,0,0)
            time.sleep(.26)
        def resume():
            last=clock()
            time.sleep(.13)
            if clock()!=last:return
            for _ in range(32):
                info=read(0x7d7c28,36)
                key=struct.unpack_from("<HH",info,32)
                report.setdefault("pauses",[]).append([clock(),list(key),info[4]])
                if key==(1,51) and info[4]:click(702,487)
                else:click(512,336)
                time.sleep(.2)
                if clock()!=last:return
            raise RuntimeError(f"MAP01 clock stayed at {last}")
        def track(label, seconds, crops=False, slot_id=0):
            samples=[]
            deadline=time.monotonic()+seconds
            while time.monotonic()<deadline:
                if len(samples)>2 and samples[-1][0]==samples[-2][0]==samples[-3][0]:resume()
                row=unit(slot_id)
                samples.append([clock(),row["cell"],row["pixel"],row["action"],row["target_cell"],row["goal"],
                                row["direction"],row["animation"],row["heading"]])
                if crops and len(samples) in (3,10,22):pic(f"{label}-{len(samples)}",around(row["screen"],(110,110)))
                time.sleep(.075)
            report[label]=samples
            persist()
        log("opening")
        if run.name.startswith("hud-survey"):
            recipe = json.loads((stage/"sortie_hud_survey.json").read_bytes())
            assert recipe["save_sha256"] == FIRST and k.GetACP() == 950
            report["survey"] = {}
            report["help"] = {}
            for name, action, x, y in recipe["steps"]:
                (click if action == "click" else move)(x, y)
                time.sleep(.4)
                log(name)
                key = read(ctrl + 0x2F15C, 6)
                report["help"][name] = [key[0], key[2], key[4], key[5]]
                for region, rect in recipe["regions"].items():
                    pic(name + "-" + region, rect)
                report["survey"][name] = [row["role"] for row in report[name]["students"] if row["selected"]]
            report["completed"] = True
            return
        report["facilities"]=[unit(i) for i in FACILITIES]
        for slot_id in range(3):
            click(26,56+58*slot_id)
            move(720,500)
            time.sleep(.4)
            log(f"portrait-{slot_id}")
            pic(f"panel-{slot_id}",(0,597,410,171))
        if run.name=="panels-big5":
            assert k.GetACP()==950
            report["completed"]=True
            return
        center(unit(1)["cell"])
        pts=[unit(i)["screen"] for i in range(3)]
        a=[min(p[0] for p in pts)-30,min(p[1] for p in pts)-32]
        b=[max(p[0] for p in pts)+30,max(p[1] for p in pts)+32]
        drag(a,b)
        log("box")
        pic("panel-box",(0,597,410,171))
        if run.name.startswith("rotor"):
            import threading
            stop_sampling=threading.Event()
            def sample_rotor():
                previous=None
                report["allocation"]=[]
                last=-1
                gaps=[]
                while not stop_sampling.is_set():
                    tick=clock()
                    if tick!=last:
                        rotor=struct.unpack("<h",read(ctrl+0x3D68+0x263C4,2))[0]
                        rows=[]
                        for slot in range(3):
                            base=ctrl+0x80AEC+slot*0x520
                            goal,gy,*way=struct.unpack("<8h",read(base+0x4D0,16))
                            state=read(base+0x290,4)
                            rows.append([goal,gy,*way,state[0],state[3],*read(base+1255,2)])
                        if tick!=clock():continue
                        if last>=0 and tick-last>1:gaps.append([last,tick])
                        value=[rotor,rows]
                        if value!=previous:
                            report["allocation"].append([tick,*value])
                            previous=value
                        last=tick
                    time.sleep(.001)
                report["sample_gaps"]=gaps
            sampler=threading.Thread(target=sample_rotor,daemon=True)
            sampler.start()
        dest=[34,22]
        report["group_destination"]=dest
        click(*at_cell(dest),right=True)
        time.sleep(.2)
        log("group-order")
        time.sleep(1.3)
        log("group-order-later")
        if run.name.endswith("formation"):
            for index, goal in enumerate([[31,22],[32,19],[31,23]]):
                resume()
                center(goal)
                xy=at_cell(goal)
                click(*xy,right=True)
                report[f"formation-{index}-click"]=[goal,xy,camera(),cursor(),list(struct.unpack("<hh",read(ctrl+0x2a34c,4)))]
                for t in range(14):
                    time.sleep(.6)
                    resume()
                    log(f"formation-{index}-{t}")
                pic(f"formation-{index}",around(at_cell(goal),(240,170)))
            report["completed"]=True
            return
        click(*at_cell([39,19]))
        log("blank-left")
        pic("panel-empty",(0,597,410,171))
        click(26,56)
        for i,(dx,dy) in enumerate([(0,-4),(4,0),(0,4),(-4,0),(3,-4),(3,4),(-3,4),(-3,-4)]):
            slot_id=[0,1,2,0,1,2,0,1][i]
            resume()
            click(26,56+58*slot_id)
            assert [unit(j)["selected"] for j in range(3)]==[int(j==slot_id) for j in range(3)]
            here=unit(slot_id)["cell"]
            center(here)
            goal=[here[0]+dx,here[1]+dy]
            click(*at_cell(goal),right=True)
            report[f"direction-{i}-command"]={"slot":slot_id,"goal":goal,"origin":here,"selected":[unit(j)["selected"] for j in range(3)]}
            track(f"direction-{i}",3.5,True,slot_id)
        for i,point in enumerate([(1,250),(0,250),(1022,250),(1023,250),(500,1),(500,0),(500,766),(500,767)]):
            center([31,43])
            move(*point)
            samples=[]
            for _ in range(20):
                samples.append([round(time.perf_counter(),4),clock(),camera()])
                time.sleep(.045)
            move(650,430)
            report[f"edge-{i}"]={"point":point,"samples":samples}
        for name,cell in [("spring",[31,30]),("tower",[17,39]),("gate",[31,43])]:
            resume()
            click(26,56)
            center(cell)
            for suffix,goal in [("approach",[cell[0],cell[1]-3]),("center",cell),("beyond",[cell[0],cell[1]+3])]:
                resume()
                center(cell)
                screen=at_cell(goal)
                move(*screen)
                time.sleep(.15)
                report[f"{name}-{suffix}-cursor"]=cursor()
                click(*screen,right=True)
                report[f"{name}-{suffix}-chosen"]=[unit(i)["selected"] for i in range(3)]
                track(f"{name}-{suffix}",18 if suffix=="approach" else 6, True)
                pic(f"{name}-{suffix}",around(at_cell(cell),(230,190)))
        log("end")
        report["completed"]=True
    finally:
        if stop_sampling is not None:
            stop_sampling.set()
            sampler.join(3)
            assert not sampler.is_alive()
        if fore():u.PostMessageW(own[0],0x10,0,0)
        if proc:
            try:proc.wait(timeout=8)
            except subprocess.TimeoutExpired:proc.terminate();proc.wait(timeout=12)
        for handle in handles.values():k.CloseHandle(handle)
        if hashlib.sha256(slot.read_bytes()).hexdigest()!=FIRST:raise RuntimeError("temporary slot identity changed")
        slot.unlink()
        report["after"]=installation(source)
        persist()
        assert before==report["after"]


if __name__=="__main__":
    stage=Path(sys.argv[1]).resolve()
    run=stage/sys.argv[2]
    assert run.parent==stage and not run.exists()
    run.mkdir()
    try:
        observe(stage,run)
    except Exception:
        (run/"error.txt").write_text(traceback.format_exc(),encoding="utf8")
        raise
    finally:
        with ZipFile(stage/(run.name+".zip"),"x",ZIP_DEFLATED) as archive:
            for path in sorted(run.iterdir()):archive.write(path,path.name)
