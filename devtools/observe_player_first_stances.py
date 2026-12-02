"""Observe the four MAP01 strategy buttons using a temporary first-week slot in the qualified guest."""
import ctypes as C
from ctypes import wintypes as W
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import time
import zlib

FIRST_SHA = "f933414d2be1d2ab575480e760986283cc8906742f34293c379f4b50583a0e96"
GAME_SHA = "030dca584a3a0b20751a72609f7acc823e8d79d820cebf1fcde8be6a791a9df7"


def button_strip():
    # Read only the 154x36 strategy buttons from the guest screen into a top-down DIB.
    x, y, w, h = 462, 649, 154, 36
    u, g = C.windll.user32, C.windll.gdi32
    bitmap_info = struct.pack("<IiiHHIIiiII",40,w,-h,1,32,0,4*w*h,0,0,0,0)
    bits = C.c_void_p()
    u.GetDC.restype = g.CreateCompatibleDC.restype = g.CreateDIBSection.restype = g.SelectObject.restype = W.HANDLE
    dc = W.HANDLE(u.GetDC(None))
    mem = W.HANDLE(g.CreateCompatibleDC(dc))
    dib = W.HANDLE(g.CreateDIBSection(dc, bitmap_info, 0, C.byref(bits), None, 0))
    old = W.HANDLE(g.SelectObject(mem,dib))
    try:
        if not g.BitBlt(mem,0,0,w,h,dc,x,y,0x00CC0020):
            raise C.WinError()
        g.GdiFlush()
        bgra = C.string_at(bits,w*h*4)
        rgb = bytearray(w*h*3)
        rgb[0::3], rgb[1::3], rgb[2::3] = bgra[2::4],bgra[1::4],bgra[0::4]
        return bytes(rgb)
    finally:
        g.SelectObject(mem,old)
        g.DeleteObject(dib)
        g.DeleteDC(mem)
        u.ReleaseDC(None,dc)


def observe(stage, label):
    sys.path.insert(0,str(stage.parent/"project"))
    from devtools.native_input_isolation import require_qualified_guest
    from capture_player_april import installation
    qualified = require_qualified_guest()
    source = stage.parent/"project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT"
    before = installation(source)
    if Path(label).name!=label or label in (".",".."): raise ValueError("Invalid run directory")
    run = stage/label
    run.mkdir(exist_ok=False)
    exe = source/"CROSS HERMIT.EXE"
    def active_game_pids():
        listing=subprocess.check_output(["tasklist.exe","/fo","csv","/nh"],creationflags=subprocess.CREATE_NO_WINDOW)
        import csv
        return {int(row[1]) for row in csv.reader(listing.decode("mbcs","replace").splitlines())
                if len(row)>1 and row[0].lower()==exe.name.lower()}
    assert not active_game_pids(), "Start from an idle original installation"
    slot = source/"SAVEDATA/FirstWeekStrategyProbe.SAV"
    assert hashlib.sha256(exe.read_bytes()).hexdigest() == GAME_SHA
    assert hashlib.sha256((stage/"prebattle.sav").read_bytes()).hexdigest() == FIRST_SHA
    with slot.open("xb") as output, (stage/"prebattle.sav").open("rb") as saved:
        shutil.copyfileobj(saved,output)
    u, k = C.windll.user32,C.windll.kernel32
    u.SetProcessDPIAware()
    k.OpenProcess.restype = W.HANDLE
    try:
        proc = subprocess.Popen([exe],cwd=source)
    except OSError:
        slot.unlink()
        raise
    h = W.HANDLE(k.OpenProcess(0x1010,False,proc.pid))
    owner_pid=proc.pid
    report = {"pid":proc.pid,"original_exe_sha256":GAME_SHA,"first_sha256":FIRST_SHA,
              "qualification_sha256":qualified["sha256"],"before":before,"observations":[]}
    def read(addr,n):
        raw = C.create_string_buffer(n)
        got = C.c_size_t()
        if not k.ReadProcessMemory(h,C.c_void_p(addr),raw,n,C.byref(got)) or got.value != n:
            raise OSError("unreadable original field")
        return raw.raw
    def uint(addr):
        return int.from_bytes(read(addr,4),"little")
    def selector():
        owner = uint(0x7A4A00)
        return uint(owner+0x30) if owner else None
    def until(check,seconds=20):
        end=time.monotonic()+seconds
        while time.monotonic()<end:
            if proc.poll() is not None:raise RuntimeError(f"Original exited {proc.returncode}")
            if check():return
            time.sleep(.12)
        raise TimeoutError(f"Original selector {selector()}")
    def foreground():
        win=u.GetForegroundWindow()
        pid=W.DWORD()
        u.GetWindowThreadProcessId(win,C.byref(pid))
        return win if pid.value==owner_pid else None
    def click(x,y):
        if not foreground() or (u.GetSystemMetrics(0),u.GetSystemMetrics(1)) != (1024,768):
            raise RuntimeError("Expected original game foreground and 1024x768 guest desktop")
        u.SetCursorPos(x,y)
        time.sleep(.10)
        u.mouse_event(2,0,0,0,0)
        try:time.sleep(.10)
        finally:u.mouse_event(4,0,0,0,0)
    def menu(x,y,old,new):
        deadline=time.monotonic()+30
        while time.monotonic()<deadline:
            current=selector()
            if current==new:return
            if current==old:click(x,y)
            time.sleep(1.0)
        raise TimeoutError(f"Menu ({x},{y}) stayed at {selector()} instead of {new}")
    try:
        def ready():
            nonlocal h,owner_pid
            win=u.GetForegroundWindow()
            title=C.create_unicode_buffer(180)
            u.GetWindowTextW(win,title,len(title))
            if not foreground() and title.value=="Cross Hermit":
                pid=W.DWORD()
                u.GetWindowThreadProcessId(win,C.byref(pid))
                candidate=W.HANDLE(k.OpenProcess(0x1010,False,pid.value))
                path=C.create_unicode_buffer(1024)
                count=W.DWORD(len(path))
                if k.QueryFullProcessImageNameW(candidate,0,path,C.byref(count)) and Path(path.value)==exe:
                    k.CloseHandle(h)
                    h=candidate
                    owner_pid=pid.value
                    report["window_pid"]=owner_pid
                else:k.CloseHandle(candidate)
            observation=[bool(foreground()), title.value, selector()]
            history=report.setdefault("startup",[])
            if not history or history[-1]!=observation:
                history.append(observation)
                (run/"startup.json").write_text(json.dumps(history),encoding="utf8")
            return foreground() and selector()==0
        until(ready,45)
        time.sleep(2)
        click(502,378)
        until(lambda:selector()==1)
        time.sleep(2)
        menu(313,539,1,13)
        deadline=time.monotonic()+30
        while selector()==13 and time.monotonic()<deadline:
            time.sleep(1)
            click(283,196)
            time.sleep(.45)
            if selector()==13:click(400,640)
            time.sleep(.65)
        until(lambda:selector()==9)
        assert struct.unpack("<hh",read(0x7a528e,4))==(4,1)
        assert struct.unpack("<3h",read(0x7a5210,6))==(3,4,9)
        deadline=time.monotonic()+30
        while selector()==9 and time.monotonic()<deadline:
            time.sleep(1)
            click(374,57)
            time.sleep(.45)
            if selector()==9:click(456,404)
            time.sleep(.65)
        until(lambda:selector()==16)
        def ctrl():
            task=uint(0x7A49F4)
            return task+0x190 if task and uint(task)==0x59A430 else 0
        def clock():
            owner=ctrl()
            return uint(owner+0x2E6F8) if owner else 0
        until(lambda:ctrl() and int.from_bytes(read(0x7F4488,2),"little")==1)
        def states():
            controller=ctrl()
            table=read(controller+0xD0C2C,250*176)
            found={}
            for slot_id in range(250):
                offset=slot_id*176
                role=struct.unpack_from("<H",table,offset+2)[0]
                if role not in (3,4,9) or table[offset+15]!=1 or table[offset+0xA4]!=0:continue
                if uint(controller+0x80AEC+0x520*slot_id+600)!=controller+0xD0C2C+offset:continue
                found[role]=[slot_id,table[offset+0x9F]]
            if len(found)!=3:
                report["unready_slots"]=found
                return []
            report["slots"]=[found[i][0] for i in (3,4,9)]
            return [found[i][1] for i in (3,4,9)]
        def running():
            last=clock()
            time.sleep(.18)
            return 0<last<clock()<20000 and len(states())==3
        end=time.monotonic()+110
        while not running() and time.monotonic()<end:
            click(702,487)
            click(512,336)
            time.sleep(.45)
        assert running()
        def selected_student():
            if uint(ctrl()+0x108b50)!=1:return False
            work=uint(ctrl()+0x108b60)
            return work and struct.unpack("<H",read(uint(work+600)+2,2))[0]==9
        deadline=time.monotonic()+8
        while not selected_student() and time.monotonic()<deadline:
            click(26,172)
            time.sleep(.4)
        assert selected_student()
        initial=states()
        report["initial"]=initial
        for i, mode in enumerate([0,1,2,3,3,initial[2]]):
            previous=states()
            click([480,518,556,594][mode],667)
            until(lambda:states()==previous[:2]+[mode],6)
            u.SetCursorPos(785,688)
            time.sleep(.35)
            assert foreground()
            picture=button_strip()
            (run/f"buttons-{i}.rgbz").write_bytes(zlib.compress(picture,9))
            report["observations"].append({"from":previous,"to":states(),"clicked":mode,"clock":clock(),
                                           "rgb_sha256":hashlib.sha256(picture).hexdigest()})
    finally:
        win=foreground()
        if win:u.PostMessageW(win,0x10,0,0)
        try:proc.wait(timeout=10)
        except subprocess.TimeoutExpired:proc.terminate();proc.wait(timeout=12)
        k.CloseHandle(h)
        assert hashlib.sha256(slot.read_bytes()).hexdigest()==FIRST_SHA
        slot.unlink()
        report["after"]=installation(source)
        assert report["after"]==before
        (run/"native.json").write_text(json.dumps(report),encoding="utf8")


if __name__ == "__main__":
    try:
        observe(Path(sys.argv[1]).resolve(),sys.argv[2] if len(sys.argv)>2 else "native-controls")
    except Exception:
        import traceback
        Path(sys.argv[1],"native-error.log").write_text(traceback.format_exc(),encoding="utf8")
        raise
