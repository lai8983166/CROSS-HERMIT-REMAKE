"""Drive the real Windows player window from the original first-week save in the qualified VM."""
import ctypes as C
from ctypes import wintypes as W
import hashlib
import json
import os
from pathlib import Path
import subprocess
import struct
import sys
import time
import traceback
from zipfile import ZipFile, ZIP_DEFLATED

from observe_map01_gestures import ROOT, FIRST, screenshot


def capture(stage, run):
    sys.path.insert(0,str(ROOT/"project"))
    from devtools.native_input_isolation import require_qualified_guest
    from capture_player_april import installation
    q= require_qualified_guest()
    project=stage/"project"
    game=ROOT/"project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT"
    import csv
    rows=subprocess.check_output(["tasklist.exe","/fo","csv","/nh"],creationflags=subprocess.CREATE_NO_WINDOW)
    assert all(row[0].lower()!="cross hermit.exe" for row in csv.reader(rows.decode("mbcs","replace").splitlines()) if row)
    before=installation(game)
    exe=next((stage/"engine").glob("*win64.exe"))
    env=os.environ.copy()
    for key in ("APPDATA","LOCALAPPDATA","TEMP","TMP"):
        temp=run/"profile"/key
        temp.mkdir(parents=True)
        env[key]=str(temp)
    slots=run/"savedata"
    slots.mkdir()
    data=(stage/"prebattle.sav").read_bytes()
    assert hashlib.sha256(data).hexdigest()==FIRST
    (slots/"FirstWeek.SAV").write_bytes(data)
    env.update(DOTNET_ROOT=str(stage/"dotnet"), CROSS_HERMIT_DATA=str(game/"DATA"),
               CROSS_HERMIT_SAVEDATA=str(slots),MAP01_PROOF=str(run))
    log=run/"engine.log"
    u=C.windll.user32
    u.SetProcessDPIAware()
    state={}
    report={"qualification":q["sha256"],"initial_save":FIRST,"original_before":before,"actions":[]}
    report["desktop"]=[u.GetSystemMetrics(0),u.GetSystemMetrics(1)]
    files=["ui/game_entry.gd","ui/player_first_battle.gd","ui/player_first_battle_field.gd","ui/player_battle_unit_panel.gd",
           "sim/school_field_session.gd","sim/school_region_route.gd","sim/school_map44_move.gd","sim/school_native_campaign.gd",
           "sim/school_sortie_session.gd","data/school_map01_regions.json","verify_map01_gestures.gd"]
    report["source_lf_sha256"]={f:hashlib.sha256((project/f).read_bytes().replace(b"\r\n",b"\n")).hexdigest() for f in files}
    def current():
        path=run/"frames.jsonl"
        if path.exists():
            lines=path.read_bytes().splitlines()
            for line in reversed(lines[-2:]):
                try:
                    row=json.loads(line)
                    state.clear()
                    state.update(row)
                    break
                except ValueError:pass
        return state
    def wait(check, timeout=18):
        end=time.monotonic()+timeout
        while time.monotonic()<end:
            current()
            if check(state):return
            if proc.poll() is not None:raise RuntimeError(f"Godot exited {proc.returncode}")
            time.sleep(.1)
        raise TimeoutError(f"Player state {state}")
    def window():
        hwnd=W.HWND(state["hwnd"])
        pid=W.DWORD()
        u.GetWindowThreadProcessId(hwnd,C.byref(pid))
        kernel=C.windll.kernel32
        kernel.OpenProcess.restype=W.HANDLE
        handle=W.HANDLE(kernel.OpenProcess(0x1000,False,pid.value))
        image=C.create_unicode_buffer(1024)
        n=W.DWORD(1024)
        try:
            assert pid.value==state["pid"] and kernel.QueryFullProcessImageNameW(handle,0,image,C.byref(n))
            assert Path(image.value)==exe
        finally:kernel.CloseHandle(handle)
        if u.GetForegroundWindow()!=hwnd.value:
            active=u.GetForegroundWindow()
            other=W.DWORD()
            foreign_thread=u.GetWindowThreadProcessId(active,C.byref(other))
            tid=kernel.GetCurrentThreadId()
            session,peer=W.DWORD(),W.DWORD()
            assert kernel.ProcessIdToSessionId(os.getpid(),C.byref(session))
            attached=False
            if active and tid!=foreign_thread:
                assert kernel.ProcessIdToSessionId(other.value,C.byref(peer)) and session.value==peer.value!=0
                attached=bool(u.AttachThreadInput(tid,foreign_thread,True))
            try:
                u.BringWindowToTop(hwnd)
                u.SetForegroundWindow(hwnd)
            finally:
                if attached:assert u.AttachThreadInput(tid,foreign_thread,False)
            time.sleep(.2)
            actual=u.GetForegroundWindow()
            caption=C.create_unicode_buffer(180)
            u.GetWindowTextW(actual,caption,len(caption))
            report.setdefault("focus",[]).append([active,other.value,attached,actual,caption.value])
            if actual!=hwnd.value:raise RuntimeError(f"Dedicated guest focus {report['focus'][-1]}, expected {hwnd.value}")
        point=W.POINT()
        rect=W.RECT()
        assert u.ClientToScreen(hwnd,C.byref(point)) and u.GetClientRect(hwnd,C.byref(rect))
        assert rect.right==1024 and rect.bottom==768, f"Win32 client {rect.right}x{rect.bottom} at {point.x},{point.y} vs engine {state.get('window')}"
        return point.x,point.y
    def move(x,y):
        ox,oy=window()
        assert 0<=x<1024 and 0<=y<768
        u.SetCursorPos(ox+x,oy+y)
        time.sleep(.06)
    def press(x,y,right=False):
        move(x,y)
        report["actions"].append(["right" if right else "left",x,y])
        u.mouse_event(8 if right else 2,0,0,0,0)
        try:time.sleep(.09)
        finally:u.mouse_event(16 if right else 4,0,0,0,0)
        time.sleep(.16)
    def record(label):
        report[label]=dict(current())
    def pic(label,rect):
        ox,oy=window()
        x,y,w,h=rect
        screenshot(run/(label+".png"),(ox+x,oy+y,w,h))
    def point(cell):
        cx,cy=current()["camera"]
        return int(32*cell[0]+16-cx),int(16*cell[1]+38-cy)
    def center(cell):
        press(796+int((cell[0]+.5)*172/64),617+int((cell[1]+.5)*128/96))
    def confirm_event():
        if current().get("stage")=="event":press(702,487)
    def observe_route(label,duration):
        rows=[]
        end=time.monotonic()+duration
        while time.monotonic()<end:
            confirm_event()
            row=current()
            if row.get("stage")=="active" and row.get("units"):
                sample=row["units"][0]
                rows.append([row["clock"],sample])
                if label.startswith("spring-") and label.endswith("center") and "spring-overlap" not in report:
                    if abs(sample[3]-1008)<=35 and abs(sample[4]-488)<=17:
                        x,y=point([31,30])
                        pic("spring-overlap",(max(0,min(794,x-115)),max(30,min(390,y-95)),230,190))
                        report["spring-overlap"]=[row["clock"],sample]
            time.sleep(.15)
        report[label]=rows
    with log.open("wb") as output:
        cmd=[exe,"--windowed","--single-window","--resolution","1024x768","--position","45,50",
             "--rendering-method","gl_compatibility","--path",project,"--script","res://verify_map01_gestures.gd"]
        proc=subprocess.Popen(cmd,env=env,stdout=output,stderr=subprocess.STDOUT)
        try:
            wait(lambda s:s.get("screen") in ("opening","title"),45)
            if state["screen"]=="opening":press(502,378)
            wait(lambda s:s.get("screen")=="title" and s.get("ready"))
            press(313,539)
            wait(lambda s:s.get("screen")=="load" and s.get("entries")==1)
            press(283,196)
            press(400,640)
            wait(lambda s:s.get("screen")=="school" and s.get("date")==[4,1])
            press(374,57)
            press(456,404)
            wait(lambda s:s.get("screen")=="sortie",35)
            end=time.monotonic()+40
            while current()["stage"] in ("opening","notice") and time.monotonic()<end:press(512,336)
            wait(lambda s:s.get("stage")=="active" and s["clock"]>0)
            record("opening")
            for i,id_ in enumerate([3,4,9]):
                press(26,56+58*i)
                move(710,505)
                wait(lambda s:s.get("selected")==[id_] and s.get("detail")==id_)
                pic(f"panel-{i}",(0,597,410,171))
            a,b=(465,170),(612,284)
            move(*a)
            u.mouse_event(2,0,0,0,0)
            try:
                for i in range(1,14):
                    move(a[0]+(b[0]-a[0])*i//13,a[1]+(b[1]-a[1])*i//13)
                pic("drag-held",(380,122,330,220))
            finally:u.mouse_event(4,0,0,0,0)
            time.sleep(.25)
            wait(lambda s:s.get("selected")==[3,4,9])
            record("box")
            goal=[31,22]
            press(*point(goal),right=True)
            wait(lambda s:len(s["trace"])==3 and [x[2] for x in s["trace"]]==[3,4,9])
            record("group-order")
            observe_route("group-motion",6.5)
            deadline=time.monotonic()+28
            while time.monotonic()<deadline:
                confirm_event()
                if [a[1:3] for a in current()["units"]]==[[33,22],[31,22],[31,24]]:break
                time.sleep(.15)
            record("group-later")
            assert [a[1:3] for a in report["group-later"]["units"]]==[[33,22],[31,22],[31,24]], "Original three arrival cells"
            press(*point([39,19]))
            wait(lambda s:s.get("selected")==[])
            pic("panel-empty",(0,597,410,171))
            press(26,56)
            for i,(x,y) in enumerate([(1,250),(0,250),(1022,250),(1023,250),(500,1),(500,0),(500,766),(500,767)]):
                center([31,43])
                move(x,y)
                time.sleep(.10)
                before_edge=list(current()["camera"])
                time.sleep(.65)
                report[f"edge-{i}"]=[[x,y],before_edge,current()["camera"]]
                move(700,500)
            facilities=[("spring",[31,30]),("tower",[17,39]),("gate",[31,43])]
            for facility,origin in facilities:
                for phase,dy in (("approach",-3),("center",0),("beyond",3)):
                    cell=[origin[0],origin[1]+dy]
                    label=facility+"-"+phase
                    confirm_event()
                    center(origin)
                    press(*point(cell),right=True)
                    observe_route(label,18 if phase=="approach" else 7)
                    x,y=point(origin)
                    pic(label,(max(0,min(794,x-115)),max(30,min(390,y-95)),230,190))
            report["completed"]=True
        finally:
            if not report.get("completed") and state.get("hwnd"):
                try:pic("diagnostic",(0,0,1024,768))
                except (AssertionError,OSError,RuntimeError):pass
            if proc.poll() is None:
                hwnd=u.GetForegroundWindow()
                pid=W.DWORD()
                u.GetWindowThreadProcessId(hwnd,C.byref(pid))
                if pid.value==state.get("pid"):u.PostMessageW(hwnd,0x10,0,0)
                try:proc.wait(timeout=5)
                except subprocess.TimeoutExpired:proc.terminate();proc.wait(timeout=5)
            report["original_after"]=installation(game)
            assert report["original_after"]==before
            (run/"graphical.json").write_text(json.dumps(report,separators=(",",":")),encoding="utf8")


if __name__=="__main__":
    stage=Path(sys.argv[1]).resolve()
    run=stage/sys.argv[2]
    assert run.parent==stage
    run.mkdir(exist_ok=False)
    sys.path.insert(0,str(ROOT/"project"))
    from devtools.native_input_isolation import require_qualified_guest
    require_qualified_guest()
    u=C.windll.user32
    u.SetProcessDPIAware()
    def mode(index):
        raw=C.create_string_buffer(220)
        struct.pack_into("<H",raw,68,220)
        return raw if u.EnumDisplaySettingsW(None,index,C.byref(raw)) else None
    old=mode(-1)
    assert old
    sizes=set()
    chosen=None
    for i in range(500):
        value=mode(i)
        if not value:break
        w,h=struct.unpack_from("<II",value,172)
        sizes.add((w,h))
        if w>=1280 and h>=900 and struct.unpack_from("<I",value,168)[0]==32:
            if chosen is None or w*h < struct.unpack_from("<I",chosen,172)[0]*struct.unpack_from("<I",chosen,176)[0]:
                chosen=value
    try:
        assert chosen is not None, f"Guest display modes {sorted(sizes)}"
        assert u.ChangeDisplaySettingsW(C.byref(chosen),4)==0
        time.sleep(.5)
        capture(stage,run)
    except Exception:
        (run/"error.txt").write_text(traceback.format_exc(),encoding="utf8")
        raise
    finally:
        assert u.ChangeDisplaySettingsW(C.byref(old),0)==0
        actual=mode(-1)
        assert actual.raw[168:184]==old.raw[168:184], "Restored guest display mode"
        (run/"display.json").write_text(json.dumps({"original":list(struct.unpack_from("<4I",old,168)),"tested":list(struct.unpack_from("<4I",chosen,168)) if chosen else None,"restored":list(struct.unpack_from("<4I",actual,168))}))
        with ZipFile(stage/(run.name+".zip"),"x",ZIP_DEFLATED) as archive:
            for item in sorted(run.iterdir()):
                if item.is_file() and item.name!="frames.jsonl":archive.write(item,item.name)
