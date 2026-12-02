"""Compare MAP01 player orders through the regular Godot window in the qualified guest."""
import csv
import ctypes as C
from ctypes import wintypes as W
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import sys
import time
import traceback
from zipfile import ZIP_DEFLATED, ZipFile

from observe_map01_gestures import FIRST, ROOT, screenshot


PARTY = [3, 4, 9]


def write_json(path, data):
    path.write_text(json.dumps(data, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")


def display_mode(user, index):
    mode = C.create_string_buffer(220)
    struct.pack_into("<H", mode, 68, len(mode))
    if user.EnumDisplaySettingsW(None, index, C.byref(mode)):
        return mode


def mode_size(mode):
    return list(struct.unpack_from("<4I", mode, 168))


class Driver:
    def __init__(self, run, proc, report):
        self.run = run
        self.proc = proc
        self.report = report
        self.user = C.windll.user32
        self.kernel = C.windll.kernel32
        self.state = {}
        self.marks = report["observations"]

    def read(self):
        if self.proc.poll() is not None:
            raise RuntimeError(f"Godot exited {self.proc.returncode}")
        path = self.run / "frames.jsonl"
        if path.exists():
            with path.open("rb") as f:
                size = f.seek(0, os.SEEK_END)
                f.seek(max(0, size - 65536))
                lines = f.read().splitlines()
            for line in reversed(lines[-2:]):
                try:
                    self.state = json.loads(line)
                    break
                except ValueError:
                    continue
        return self.state

    def wait(self, label, test, timeout=30):
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            state = self.read()
            if test(state):
                return state
            time.sleep(.035)
        raise TimeoutError(f"{label}: {self.state}")

    def mark(self, label, state=None):
        self.marks[label] = self.read() if state is None else state
        return self.marks[label]

    def window(self):
        hwnd = W.HWND(self.state["hwnd"])
        pid = W.DWORD()
        self.user.GetWindowThreadProcessId(hwnd, C.byref(pid))
        if pid.value != self.proc.pid or pid.value != self.state["pid"]:
            raise RuntimeError("The window no longer belongs to the launched engine")
        if self.user.GetForegroundWindow() != hwnd.value:
            active = self.user.GetForegroundWindow()
            other = W.DWORD()
            other_thread = self.user.GetWindowThreadProcessId(active, C.byref(other))
            tid = self.kernel.GetCurrentThreadId()
            attached = False
            if active and tid != other_thread:
                local, peer = W.DWORD(), W.DWORD()
                if not (self.kernel.ProcessIdToSessionId(os.getpid(), C.byref(local))
                        and self.kernel.ProcessIdToSessionId(other, C.byref(peer))
                        and local.value == peer.value != 0):
                    raise RuntimeError("Focus crossed guest sessions")
                attached = bool(self.user.AttachThreadInput(tid, other_thread, True))
            try:
                self.user.BringWindowToTop(hwnd)
                self.user.SetForegroundWindow(hwnd)
            finally:
                if attached and not self.user.AttachThreadInput(tid, other_thread, False):
                    raise RuntimeError("Could not detach the guest input queue")
            time.sleep(.18)
            if self.user.GetForegroundWindow() != hwnd.value:
                raise RuntimeError("Guest foreground window does not match this run")
        origin, rect = W.POINT(), W.RECT()
        if not (self.user.GetClientRect(hwnd, C.byref(rect)) and (rect.right, rect.bottom) == (1024, 768)
                and self.user.ClientToScreen(hwnd, C.byref(origin))):
            raise RuntimeError("Unexpected guest client dimensions")
        return origin.x, origin.y

    def move(self, point):
        x, y = map(round, point)
        ox, oy = self.window()
        if not (0 <= x < 1024 and 0 <= y < 768 and self.user.SetCursorPos(ox + x, oy + y)):
            raise RuntimeError(f"Invalid guest mouse point {point}")

    def click(self, point, right=False):
        self.move(point)
        time.sleep(.06)
        self.window()
        self.report["actions"].append(["right" if right else "left", *point])
        self.user.mouse_event(8 if right else 2, 0, 0, 0, 0)
        try:
            time.sleep(.085)
        finally:
            self.user.mouse_event(16 if right else 4, 0, 0, 0, 0)
        time.sleep(.13)

    def picture(self, name, rect, since=None):
        ox, oy = self.window()
        x, y, w, h = rect
        start = time.perf_counter()
        screenshot(self.run / (name + ".png"), (ox + x, oy + y, w, h))
        info = {"rect":rect, "state_ms":self.read().get("ms")}
        if since is not None:
            info["ms_from_down"] = [round(1000 * (start - since)), round(1000 * (time.perf_counter() - since))]
        self.report["pictures"][name] = info

    def enter(self):
        s = self.wait("title or opening", lambda s: s.get("screen") in ("opening", "title"), 55)
        if s["screen"] == "opening":
            self.click((502, 378))
        self.wait("title ready", lambda s: s.get("screen") == "title" and s.get("ready"))
        self.click((313, 539))
        self.wait("one load entry", lambda s: s.get("screen") == "load" and s.get("entries") == 1)
        self.click((283, 196))
        self.click((400, 640))
        self.wait("first week", lambda s: s.get("screen") == "school" and s.get("date") == [4, 1])
        self.click((374, 57))
        self.click((456, 404))
        self.wait("opening pages", lambda s: s.get("stage") in ("opening", "notice"), 45)
        deadline = time.monotonic() + 55
        while self.read().get("stage") in ("opening", "notice") and time.monotonic() < deadline:
            self.click((512, 336))
        self.wait("active field", lambda s: s.get("stage") == "active" and s.get("clock", 0) > 0)

    def box(self, label):
        s = self.mark(label + "-before")
        centers = [u["hit_center"] for u in s["party"].values()]
        start = (math.floor(min(p[0] for p in centers)) - 26, math.floor(min(p[1] for p in centers)) - 29)
        end = (math.ceil(max(p[0] for p in centers)) + 26, math.ceil(max(p[1] for p in centers)) + 29)
        self.move(start)
        time.sleep(.07)
        self.window()
        self.report["actions"].append(["box", start, end])
        self.user.mouse_event(2, 0, 0, 0, 0)
        try:
            for i in range(1, 9):
                self.move([a + (b-a)*i/8 for a, b in zip(start, end)])
                time.sleep(.045)
            self.wait("held selection rectangle", lambda s: s.get("drag"), 3)
            if label == "first-box":
                self.picture("box-held", (start[0]-8, start[1]-8, end[0]-start[0]+16, end[1]-start[1]+16))
        finally:
            self.user.mouse_event(4, 0, 0, 0, 0)
        self.mark(label, self.wait(label, lambda s: not s.get("drag") and s.get("selected") == PARTY))
        if label == "first-box":
            self.picture("box-selected", (start[0]-8, start[1]-8, end[0]-start[0]+16, end[1]-start[1]+16))

    def order(self, label, cell, ids, burst=False):
        before = self.mark(label + "-before")
        cx, cy = before["camera"]
        point = (round(32*cell[0]+16-cx), round(16*cell[1]+38-cy))
        if not (0 <= point[0] < 1024 and 30 <= point[1] < 600):
            raise RuntimeError(f"Goal {cell} outside the battlefield at camera {before['camera']}")
        if before["selected"] != ids or before["stage"] != "active":
            raise RuntimeError(f"Unexpected selection/phase before {label}")
        if burst:
            self.move(point)
            time.sleep(.18)
            rect = (point[0]-64, point[1]-56, 128, 112)
            self.picture("goal-before", rect)
            self.report["actions"].append(["right", *point])
            self.window()
            down = time.perf_counter()
            self.user.mouse_event(8, 0, 0, 0, 0)
            try:
                for i, ms in enumerate((0, 22, 48, 75)):
                    time.sleep(max(0, down + ms/1000 - time.perf_counter()))
                    self.picture(f"goal-{i:02d}", rect, down)
            finally:
                self.user.mouse_event(16, 0, 0, 0, 0)
            for i, ms in enumerate((102, 145, 220, 330, 500, 750), start=4):
                time.sleep(max(0, down + ms/1000 - time.perf_counter()))
                self.picture(f"goal-{i:02d}", rect, down)
        else:
            self.click(point, right=True)
        accepted = self.wait(label, lambda s: s["trace_count"] == before["trace_count"] + len(ids)
                             and all(r[1:5] == [3, role, *cell] and r[5:] in ([], [1])
                                     for role, r in zip(ids, s["trace"][-len(ids):])), 4)
        self.mark(label, accepted)

    def settled(self, label, ids):
        stable = None
        samples = []
        last_clock = -1000
        def stopped(s):
            nonlocal stable, last_clock
            if s.get("stage") != "active":
                raise RuntimeError(f"Battle interrupted during {label}: {s.get('stage')}")
            if s["clock"] - last_clock >= 15:
                samples.append([s["clock"], [[u["cell"],u["foot"],u["destination"],u["steps"]]
                                            for u in (s["party"][str(i)] for i in PARTY)]])
                last_clock = s["clock"]
            if any(s["party"][str(i)]["steps"] for i in ids):
                stable = None
                return False
            feet = [s["party"][str(i)]["foot"] for i in ids]
            if stable is None or feet != stable[1]:
                stable = (s["clock"], feet)
            return s["clock"] - stable[0] >= 18
        self.report["routes"][label] = samples
        self.mark(label, self.wait(label, stopped, 42))

    def standard_guard(self):
        for i, (role, cell) in enumerate(zip(PARTY, ((15, 38), (47, 38), (31, 27)))):
            label = f"standard-{role}"
            self.click((26, 56 + 58*i))
            selected = self.wait(label + " portrait", lambda s: s["selected"] == [role])
            self.mark(label + "-selected", selected)
            # MAP01's 64 x 96 cells are shown in a 172 x 128 minimap.
            self.click((796 + int((cell[0]+.5)*172/64), 617 + int((cell[1]+.5)*128/96)))
            centered = self.wait(label + " minimap", lambda s: s["camera"] != selected["camera"])
            self.mark(label + "-camera", centered)
            self.order(label + "-order", cell, [role])
            before = self.marks[label + "-order-before"]["party"][str(role)]

            def walking(s):
                unit = s["party"][str(role)]
                return (s["stage"] == "active" and s["selected"] == [role]
                        and unit["destination"] == list(cell) and unit["steps"] > 0
                        and unit["foot"] != before["foot"])

            self.mark(label + "-moving", self.wait(label + " motion", walking, 12))

    def exercise(self):
        self.enter()
        idle = self.mark("idle-start")
        if idle["selected"]:
            raise RuntimeError("Expected an unselected party before the idle interval")
        for t in (30, 60, 90, 120):
            state = self.wait("idle sample", lambda s: s.get("clock", 0) >= idle["clock"]+t, 12)
            if state["stage"] != "active" or state["trace_count"] != idle["trace_count"]:
                raise RuntimeError("Unexpected battle phase or player command during idle observation")
            self.mark(f"idle-{t}", state)
        self.box("first-box")
        self.order("group-order", (31, 22), PARTY, burst=True)
        self.settled("group-still", PARTY)
        self.click((26, 56))
        self.mark("select-support", self.wait("select support", lambda s: s.get("selected") == [3]))
        self.order("support-order", (29, 24), [3])
        source = self.marks["support-order-before"]["party"]["3"]
        s = self.wait("support in motion", lambda s: (s["party"]["3"]["steps"] > 0
                      and s["party"]["3"]["cell"] != source["cell"]
                      and s["party"]["3"]["foot"] != source["foot"]), 12)
        self.mark("support-moving", s)
        self.order("redirect-order", (33, 22), [3])
        if self.marks["redirect-order-before"]["party"]["3"]["steps"] == 0:
            raise RuntimeError("Support arrived before redirect")
        self.settled("redirect-still", [3])
        self.box("regroup-box")
        self.order("regroup-order", (32, 19), PARTY)
        self.settled("regroup-still", PARTY)
        self.standard_guard()


def capture(stage, run, report):
    from capture_player_april import installation

    game = ROOT / "project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT"
    tasks = subprocess.check_output(["tasklist.exe", "/fo", "csv", "/nh"], creationflags=subprocess.CREATE_NO_WINDOW)
    if any(row and row[0].lower() == "cross hermit.exe" for row in csv.reader(tasks.decode("mbcs", "replace").splitlines())):
        raise RuntimeError("Original game already running")
    before = installation(game)
    report["original_before"] = before
    engine, = (stage / "engine").glob("*win64.exe")
    project = stage / "project"
    env = os.environ.copy()
    for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
        folder = run / "profile" / key
        folder.mkdir(parents=True)
        env[key] = str(folder)
    slots = run / "savedata"
    slots.mkdir()
    save = (stage / "prebattle.sav").read_bytes()
    if hashlib.sha256(save).hexdigest() != FIRST:
        raise RuntimeError("First-week save hash mismatch")
    (slots / "FirstWeek.SAV").write_bytes(save)
    env.update(DOTNET_ROOT=str(stage / "dotnet"), CROSS_HERMIT_DATA=str(game / "DATA"),
               CROSS_HERMIT_SAVEDATA=str(slots), MAP01_PROOF=str(run))
    scripts = ["verify_map01_gestures.gd","compare_sortie_observer.gd","ui/game_entry.gd",
               "ui/player_first_battle.gd","ui/player_sortie_battle.gd","ui/player_first_battle_field.gd","sim/school_one_battle.gd",
               "sim/school_sortie_session.gd","sim/school_native_campaign.gd","sim/school_map44_move.gd"]
    report["source_lf_sha256"] = {f: hashlib.sha256((project / f).read_bytes().replace(b"\r\n", b"\n")).hexdigest() for f in scripts}
    report["driver_lf_sha256"] = hashlib.sha256(Path(__file__).read_bytes().replace(b"\r\n", b"\n")).hexdigest()
    cmd = [engine, "--windowed", "--single-window", "--resolution", "1024x768", "--position", "45,50",
           "--rendering-method", "gl_compatibility", "--path", project, "--script", "res://compare_sortie_observer.gd"]
    with (run / "engine.log").open("xb") as log:
        proc = subprocess.Popen(cmd, env=env, stdout=log, stderr=subprocess.STDOUT)
        driver = Driver(run, proc, report)
        try:
            driver.exercise()
        finally:
            if proc.poll() is None:
                if driver.state.get("hwnd") and proc.pid == driver.state.get("pid"):
                    pid = W.DWORD()
                    hwnd = W.HWND(driver.state["hwnd"])
                    driver.user.GetWindowThreadProcessId(hwnd, C.byref(pid))
                    if pid.value == proc.pid:
                        driver.user.PostMessageW(hwnd, 0x10, 0, 0)
                try:
                    proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    proc.terminate()
                    proc.wait(timeout=5)
            report["engine_exit"] = proc.returncode
            report["original_after"] = installation(game)
            if before != report["original_after"]:
                raise RuntimeError("Original installation changed during the run")
    if proc.returncode or b"ERROR:" in (run / "engine.log").read_bytes():
        raise RuntimeError("Check the engine exit code and engine.log")


def main(stage, label):
    sys.path.insert(0, str(ROOT / "project"))
    from devtools.native_input_isolation import require_qualified_guest
    qualification = require_qualified_guest()
    if not label or Path(label).name != label or label in (".", ".."):
        raise ValueError("Use a new run name directly under the stage")
    run = stage / label
    archive = stage / (label + ".zip")
    if archive.exists():
        raise FileExistsError(archive)
    run.mkdir()
    user = C.windll.user32
    user.SetProcessDPIAware()
    original = display_mode(user, -1)
    chosen = None
    report = {"qualification":qualification["sha256"], "initial_save":FIRST, "actions":[],
              "observations":{}, "routes":{}, "pictures":{}, "completed":False}
    restored = None
    try:
        if original is None:
            raise RuntimeError("Guest display mode unavailable")
        for i in range(500):
            candidate = display_mode(user, i)
            if candidate is None:
                break
            depth, width, height, _ = mode_size(candidate)
            if depth == 32 and width >= 1280 and height >= 900:
                if chosen is None or width*height < mode_size(chosen)[1]*mode_size(chosen)[2]:
                    chosen = candidate
        if chosen is None or user.ChangeDisplaySettingsW(C.byref(chosen), 4) != 0:
            raise RuntimeError("Could not set the qualified guest capture resolution")
        time.sleep(.5)
        capture(stage, run, report)
        report["completed"] = True
    except Exception:
        (run / "error.txt").write_text(traceback.format_exc(), encoding="utf-8")
        raise
    finally:
        if original is not None:
            result = user.ChangeDisplaySettingsW(C.byref(original), 0)
            restored = display_mode(user, -1)
            restore_ok = result == 0 and restored is not None and mode_size(original) == mode_size(restored)
        else:
            restore_ok = False
        report["completed"] &= restore_ok
        write_json(run / "graphical.json", report)
        write_json(run / "display.json", {name:mode_size(mode) if mode is not None else None for name, mode in
                                          (("original",original),("tested",chosen),("restored",restored))})
        with ZipFile(archive, "x", ZIP_DEFLATED) as zipped:
            for file in sorted(run.iterdir()):
                if file.is_file() and file.name != "frames.jsonl":
                    zipped.write(file, file.name)
        if not restore_ok:
            raise RuntimeError("Guest display mode restoration unverified")


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve(), sys.argv[2])
