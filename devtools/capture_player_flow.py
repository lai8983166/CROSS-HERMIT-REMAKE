"""Run each opening route in a fresh qualified guest profile and measure its actual Win32 client."""
import argparse
import ctypes
from ctypes import wintypes
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from zipfile import ZIP_DEFLATED, ZipFile


def client_window():
    user = ctypes.windll.user32
    user.GetForegroundWindow.restype = wintypes.HWND
    window = user.GetForegroundWindow()
    if not window:
        return None
    title = ctypes.create_unicode_buffer(160)
    user.GetWindowTextW(wintypes.HWND(window), title, len(title))
    if "Cross Hermit" not in title.value:
        return None
    pid = wintypes.DWORD()
    rect = wintypes.RECT()
    origin = wintypes.POINT()
    handle = wintypes.HWND(window)
    user.GetWindowThreadProcessId(handle, ctypes.byref(pid))
    if not user.GetClientRect(handle, ctypes.byref(rect)) or not user.ClientToScreen(handle, ctypes.byref(origin)):
        return None
    return [pid.value, origin.x, origin.y, rect.right, rect.bottom]


def capture(stage, size, label):
    sys.path.insert(0, str(stage.parent / "project"))
    from devtools.native_input_isolation import require_qualified_guest
    if __package__:
        from .capture_player_april import installation
    else:
        from capture_player_april import installation
    qualification = require_qualified_guest()
    ctypes.windll.user32.SetProcessDPIAware()
    desktop = [ctypes.windll.user32.GetSystemMetrics(i) for i in (0, 1)]
    requested = tuple(map(int, size.split("x")))
    assert requested in ((1024, 768), (1360, 768))
    assert all(w >= n for w, n in zip(desktop, requested))
    project = stage / "project"
    data = Path(os.environ.get("CROSS_HERMIT_DATA", stage.parent / "project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT/DATA"))
    if Path(label).name != label or label in (".", ".."):
        raise ValueError("Choose a new name for the run")
    run = stage / label
    run.mkdir(exist_ok=False)
    env = os.environ.copy()
    for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
        path = run / "profile" / key
        path.mkdir(parents=True)
        env[key] = str(path)
    env.update(DOTNET_ROOT=str(stage / "dotnet"), CROSS_HERMIT_DATA=str(data),
               CROSS_HERMIT_SAVEDATA=str(run / "external-empty"), APRIL_PROOF=str(run), APRIL_FLOW_SIZE=size)
    before = installation(data.parent)
    scripts = sorted([*project.glob("ui/*.gd"), *project.glob("sim/*.gd"), *project.glob("*.gd"),
                      *project.glob("*.tscn"), project / "project.godot", *project.glob("data/player_*.json")])
    sources = {p.relative_to(project).as_posix(): hashlib.sha256(p.read_bytes().replace(b"\r\n", b"\n")).hexdigest() for p in scripts}
    engine = next((stage / "engine").glob("*console.exe"))
    windows = {}
    for mode in ("new", "resume", "resume-first", "stances"):
        seen = set()
        log = run / (mode + ".log")
        with log.open("xb") as output:
            driver = "verify_player_stance_buttons.gd" if mode=="stances" else "verify_player_flow.gd"
            cmd = [engine, "--windowed", "--resolution", size, "--position", "52,56",
                   "--rendering-method", "gl_compatibility", "--path", project,
                   "--script", "res://"+driver, "--", mode]
            with subprocess.Popen(cmd, env=env, stdout=output, stderr=subprocess.STDOUT) as proc:
                deadline = time.monotonic() + 900
                while proc.poll() is None:
                    geometry = client_window()
                    if geometry:
                        seen.add(tuple(geometry))
                    if time.monotonic() > deadline:
                        proc.terminate()
                        raise TimeoutError(mode)
                    time.sleep(.3)
                if proc.returncode:
                    raise RuntimeError(f"{mode} exited {proc.returncode}")
        if b"ERROR:" in log.read_bytes():
            raise RuntimeError(f"Engine error in {mode}")
        pid = json.loads((run / (mode + ".json")).read_bytes())["pid"]
        own = [list(s) for s in sorted(seen) if s[0] == pid and s[3:5] == requested]
        if not own or not all(0 <= x and 0 <= y and x+w <= desktop[0] and y+h <= desktop[1] for _, x, y, w, h in own):
            raise RuntimeError(f"Game client not fully observed on its desktop: {own} {desktop}")
        windows[mode] = own
    after = installation(data.parent)
    if after != before:
        raise ValueError("Original save inventory changed")
    receipt = dict(qualification_sha256=qualification["sha256"], desktop=desktop, requested=requested,
                   windows=windows, original_installation=after, sources=sources)
    (run / "environment.json").write_text(json.dumps(receipt), encoding="utf8")
    with ZipFile(run / "capture.zip", "x", ZIP_DEFLATED) as archive:
        for path in sorted(run.iterdir()):
            if path.suffix in (".log", ".jsonl", ".json", ".png", ".SAV", ".rgb"):
                archive.write(path, path.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", type=Path)
    parser.add_argument("size", choices=["1024x768", "1360x768"])
    parser.add_argument("label")
    args = parser.parse_args()
    try:
        capture(args.stage.resolve(), args.size, args.label)
    except Exception:
        import traceback
        (args.stage / ("failure-" + Path(args.label).name + ".log")).write_text(traceback.format_exc(), encoding="utf8")
        raise
