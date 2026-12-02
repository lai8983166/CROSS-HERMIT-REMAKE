"""Observe a guard, diversion, changed order and regroup in the dedicated MAP01 guest."""
import csv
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
import traceback
from zipfile import ZipFile, ZIP_DEFLATED

from observe_map01_gestures import FIRST, GAME, ROOT, screenshot, wait_for


class Game:
    def __init__(self, exe):
        self.exe = exe
        self.u = C.windll.user32
        self.k = C.windll.kernel32
        self.u.SetProcessDPIAware()
        self.k.OpenProcess.restype = W.HANDLE
        self.hwnd = self.handle = None
        self.ctrl = 0

    def foreground(self):
        win = self.u.GetForegroundWindow()
        if self.hwnd and self.hwnd == win:
            return True
        pid = W.DWORD()
        self.u.GetWindowThreadProcessId(win, C.byref(pid))
        h = self.k.OpenProcess(0x1010, False, pid.value)
        if h:
            path, length = C.create_unicode_buffer(1024), W.DWORD(1024)
            if self.k.QueryFullProcessImageNameW(W.HANDLE(h), 0, path, C.byref(length)) and Path(path.value) == self.exe:
                if self.handle:
                    self.k.CloseHandle(self.handle)
                self.hwnd, self.handle = win, W.HANDLE(h)
                return True
            self.k.CloseHandle(W.HANDLE(h))
        return False

    def read(self, addr, length):
        buf, got = C.create_string_buffer(length), C.c_size_t()
        ok = self.k.ReadProcessMemory(self.handle, C.c_void_p(addr), buf, length, C.byref(got))
        if not ok or got.value != length:
            raise OSError(f"Could not read {addr:x}")
        return buf.raw

    def word(self, addr):
        return int.from_bytes(self.read(addr, 4), "little")

    def selector(self):
        main = self.word(0x7A4A00)
        return self.word(main+0x30) if main else None

    def move(self, pt):
        assert self.foreground() and (self.u.GetSystemMetrics(0), self.u.GetSystemMetrics(1)) == (1024,768)
        assert 0 <= pt[0] < 1024 and 0 <= pt[1] < 768, pt
        self.u.SetCursorPos(*pt)

    def click(self, pt, right=False):
        self.move(pt)
        time.sleep(.06)
        self.u.mouse_event(8 if right else 2,0,0,0,0)
        try:
            time.sleep(.08)
        finally:
            self.u.mouse_event(16 if right else 4,0,0,0,0)

    def enter(self, wait_for_active=True):
        wait_for(lambda: self.foreground() and self.selector() == 0, 55)
        time.sleep(2)
        for old, new, points in ((0,1,[(502,378)]),(1,13,[(313,539)]),(13,9,[(283,196),(400,640)]),
                                  (9,16,[(374,57),(456,404)])):
            limit = time.monotonic()+40
            while self.selector() == old and time.monotonic() < limit:
                time.sleep(.8)
                for point in points:
                    if self.selector() == old:
                        self.click(point)
                        time.sleep(.55)
            wait_for(lambda: self.selector() == new, 6)
            if new == 9:
                assert struct.unpack("<hh",self.read(0x7A528E,4)) == (4,1)
                assert struct.unpack("<3h",self.read(0x7A5210,6)) == (3,4,9)
        def ready():
            task = self.word(0x7A49F4)
            if task and self.word(task) == 0x59A430 and self.read(0x7F4488,2) == b"\x01\x00":
                self.ctrl = task+0x190
                return True
        wait_for(ready, 25)
        if not wait_for_active:
            return
        def active():
            a = self.clock()
            time.sleep(.14)
            if a and self.clock() > a:
                return True
            self.click((702,487))
            self.click((512,336))
        wait_for(active, 100)

    def clock(self):
        return self.word(self.ctrl+0x2e6f8)

    def unit(self, slot):
        raw = self.read(self.ctrl+0x80aec+slot*0x520, 0x520)
        record = struct.unpack_from("<I",raw,0x258)[0]
        assert record == self.ctrl+0xd0c2c+slot*176
        role = int.from_bytes(self.read(record+2,2),"little")
        assert role == (3,4,9)[slot]
        pos = [n>>16 for n in struct.unpack_from("<ii",raw,0x2ec)]
        return dict(role=role, selected=raw[0x28c], action=raw[0x290], cell=list(raw[0x4e7:0x4e9]),
                    feet=pos, request=list(struct.unpack_from("<hh",raw,0x4cc)),
                    goal=list(struct.unpack_from("<hh",raw,0x4d0)),
                    hit=list(struct.unpack("<4b",self.read(0x615e5c+raw[0x502]*4,4))))

    def camera(self):
        return struct.unpack("<hh",self.read(self.ctrl+0x2a30e,4))

    def screen(self, world):
        cx, cy = self.camera()
        return (world[0]-cx, world[1]-cy+30)

    def drag_party(self):
        points = []
        for slot in range(3):
            unit = self.unit(slot)
            x,y = self.screen(unit["feet"])
            ox,oy,_,_ = unit["hit"]
            points.append((x+ox,y+oy))
        start = (min(p[0] for p in points)-25,min(p[1] for p in points)-25)
        end = (max(p[0] for p in points)+25,max(p[1] for p in points)+25)
        self.move(start)
        self.u.mouse_event(2,0,0,0,0)
        try:
            for i in range(1,11):
                self.move(tuple(a+(b-a)*i//10 for a,b in zip(start,end)))
                time.sleep(.04)
        finally:
            self.u.mouse_event(4,0,0,0,0)
        wait_for(lambda: all(self.unit(s)["selected"] for s in range(3)), 3)

    def settle(self):
        last = None
        stationary = 0
        limit = time.monotonic()+25
        while time.monotonic() < limit:
            rows = [self.unit(s) for s in range(3)]
            here = [r["feet"] for r in rows]
            clock = self.clock()
            if last and clock == last[1]:
                info = self.read(0x7d7c28,36)
                if info[4] and struct.unpack_from("<HH",info,32) == (1,51):
                    self.click((702,487))
            if last and here == last[0] and clock > last[1]:
                stationary += 1
                if stationary >= 6:
                    return
            else:
                stationary = 0
            last = (here,clock)
            time.sleep(.2)
        raise TimeoutError("Units did not settle")


def sample_goal_clock(game):
    """Follow the one marker work area from mouse-down until its original completion."""
    pt = game.screen((1008, 360))
    game.move(pt)
    time.sleep(.06)
    assert game.foreground()
    rows = []
    started = time.monotonic()
    down = True
    game.u.mouse_event(8,0,0,0,0)
    try:
        while time.monotonic() - started < 4:
            if down and time.monotonic() - started >= .08:
                game.u.mouse_event(16,0,0,0,0)
                down = False
            clock = game.clock()
            center = struct.unpack("<hh",game.read(game.ctrl+0x10f9c0,4))
            complete, age = struct.unpack("<B5xh",game.read(game.ctrl+0x109d84,8))
            remaining, = struct.unpack("<h",game.read(game.ctrl+0x109dc8+0xe,2))
            if clock == game.clock():
                row = [clock,*center,age,remaining,complete]
                if not rows or row != rows[-1]:
                    rows.append(row)
                if center == (-1,-1) and complete and any(r[1:3] == [1008,360] for r in rows):
                    return rows
            time.sleep(.001)
    finally:
        if down:
            game.u.mouse_event(16,0,0,0,0)
    raise TimeoutError(f"Marker did not complete: {rows[-3:]}")


def observe(stage, run, early_redirect, goal_clock=False, field_probe=None, wait_for_active=True):
    sys.path[:0] = [str(stage),str(ROOT/"project")]
    from devtools.native_input_isolation import require_qualified_guest
    from capture_player_april import installation
    qual = require_qualified_guest()
    source = ROOT/"project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT"
    exe = source/"CROSS HERMIT.EXE"
    slot = source/"SAVEDATA/FirstWeekStrategyProbe.SAV"
    file = stage/"prebattle.sav"
    assert hashlib.sha256(file.read_bytes()).hexdigest() == FIRST and hashlib.sha256(exe.read_bytes()).hexdigest() == GAME
    tasks = subprocess.check_output(["tasklist.exe","/fo","csv","/nh"], creationflags=subprocess.CREATE_NO_WINDOW)
    assert not any(r[0].lower() == exe.name.lower() for r in csv.reader(tasks.decode("mbcs","replace").splitlines()) if r)
    game = Game(exe)
    report = dict(save=FIRST, exe=GAME, qualification=qual["sha256"], before=installation(source), observations={})
    def persist():
        (run/"native.json").write_text(json.dumps(report, separators=(",",":")),encoding="utf8")
    def snap(name):
        report["observations"][name] = dict(clock=game.clock(),camera=game.camera(),
              students=[game.unit(s) for s in range(3)], marker_center=struct.unpack("<hh",game.read(game.ctrl+0x10f9c0,4)))
        persist()
    def order(cell):
        pos = game.screen((cell[0]*32+16,cell[1]*16+8))
        game.click(pos,True)
        return pos
    proc = None
    with slot.open("xb") as f:
        with file.open("rb") as src: shutil.copyfileobj(src,f)
    try:
        proc = subprocess.Popen([exe],cwd=source)
        game.enter(wait_for_active)
        if field_probe is not None:
            report["rally"] = field_probe(game)
            report["completed"] = True
            return
        snap("idle-start")
        mark = game.clock()
        wait_for(lambda:game.clock() >= mark+55, 6)
        snap("idle-end")
        if goal_clock:
            report["unselected_goal_clock"] = sample_goal_clock(game)
            snap("unselected-goal-ended")
            before = report["observations"]["idle-end"]["students"]
            after = report["observations"]["unselected-goal-ended"]["students"]
            assert all(not a["selected"] and a["feet"] == b["feet"] for a,b in zip(after,before))
        game.drag_party()
        snap("guard-selected")
        if goal_clock:
            report["goal_clock_columns"] = ["clock","center_x","center_y","age","remaining","complete"]
            report["goal_clock"] = sample_goal_clock(game)
            report["completed"] = True
            return
        pos = game.screen((31*32+16,22*16+8))
        rect = (pos[0]-48,pos[1]-48,96,96)
        game.move(pos)
        time.sleep(.12)
        screenshot(run/"guard-before.png",rect)
        order((31,22))
        for i in range(5):
            screenshot(run/f"guard-{i}.png",rect)
            snap(f"guard-{i}")
            time.sleep(.04)
        game.settle()
        snap("guard-settled")
        game.click((26,56))
        wait_for(lambda:[game.unit(s)["selected"] for s in range(3)]==[1,0,0],3)
        snap("support-selected")
        origin = game.unit(0)
        order((29,24))
        def left_origin():
            u = game.unit(0)
            if early_redirect:
                return u["feet"] != origin["feet"]
            # 48D720 compares the integer part of the actual 16.16 feet to the clicked cell.
            return [u["feet"][0]//32,u["feet"][1]//16] != origin["cell"]
        wait_for(left_origin,5)
        snap("support-moving")
        order((33,22))
        time.sleep(.22)
        snap("support-changed")
        game.settle()
        snap("support-settled")
        game.drag_party()
        snap("regroup-selected")
        order((32,19))
        time.sleep(.3)
        snap("regroup-start")
        game.settle()
        snap("regroup-settled")
        if not early_redirect:
            for slot_id,cell in enumerate(((15,38),(47,38),(31,27))):
                # MAP01 can pause for a scripted notice during a longer diversion.
                def active_field():
                    tick = game.clock()
                    time.sleep(.16)
                    if game.clock() != tick:
                        return True
                    info = game.read(0x7d7c28,36)
                    game.click((702,487) if info[4] and struct.unpack_from("<HH",info,32)==(1,51) else (512,336))
                    return False
                wait_for(active_field, 18)
                game.click((26,56+58*slot_id))
                time.sleep(.5)
                wait_for(lambda:[game.unit(s)["selected"] for s in range(3)] ==
                         [int(s == slot_id) for s in range(3)],3)
                left,top,width,height = struct.unpack("<4i", game.read(0x7a2970,16))
                game.click((left+int((cell[0]+.5)*width/64), top+int((cell[1]+.5)*height/96)))
                time.sleep(.75)
                wait_for(active_field, 18)
                snap(f"standard-before-{slot_id}")
                point = order(cell)
                time.sleep(.3)
                report.setdefault("standard_clicks",[]).append([cell,point,game.camera(),
                        list(struct.unpack("<BBhhh",game.read(game.ctrl+0x3098c,8)))])
                snap(f"standard-click-{slot_id}")
                expected = [cell[0]*32+16,cell[1]*16+8]
                old_feet = report["observations"][f"standard-before-{slot_id}"]["students"][slot_id]["feet"]
                # A regional route may already have installed its first waypoint by this sample.
                wait_for(lambda:game.unit(slot_id)["feet"] != old_feet,5)
                snap(f"standard-defence-{slot_id}")
                assert report["observations"][f"standard-click-{slot_id}"]["marker_center"] == tuple(expected)
        report["completed"] = True
    finally:
        if proc:
            if game.foreground(): game.u.PostMessageW(game.hwnd,0x10,0,0)
            try:proc.wait(timeout=10)
            except subprocess.TimeoutExpired:proc.terminate(); proc.wait(timeout=12)
        if game.handle:game.k.CloseHandle(game.handle)
        assert hashlib.sha256(slot.read_bytes()).hexdigest()==FIRST
        slot.unlink()
        report["after"] = installation(source)
        persist()
        assert report["after"] == report["before"]


if __name__ == "__main__":
    stage = Path(sys.argv[1]).resolve()
    label = sys.argv[2]
    if stage.parent != ROOT or Path(label).name != label or label in (".",".."):
        raise ValueError("Expected a fresh owned run directory")
    run = stage/label
    run.mkdir(exist_ok=False)
    try:
        observe(stage,run,"--early-redirect" in sys.argv[3:], "--goal-clock" in sys.argv[3:])
    except Exception:
        (run/"error.txt").write_text(traceback.format_exc(),encoding="utf8")
        raise
    finally:
        with ZipFile(stage/(label+".zip"),"x",ZIP_DEFLATED) as archive:
            for f in sorted(run.iterdir()): archive.write(f,f.name)
