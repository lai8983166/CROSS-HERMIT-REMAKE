"""Bounded MAP01 reference crops from the isolated guest's actual battle window."""
from pathlib import Path
import struct
import sys
import time
import traceback
from zipfile import ZipFile, ZIP_DEFLATED
from compare_sortie_native import ROOT, observe, screenshot


def cast(game, folder, skill, roster=False):
    slot=0 if skill in (57,59) else 2
    equipped=int(skill in (31,59))
    record=game.ctrl+0xd0c2c+slot*176
    initial=struct.unpack("<H",game.read(record+0x1c,2))[0]
    game.click((26,56+58*slot))
    time.sleep(.7)
    for i in range(3):
        game.click((518 if equipped else 480,626))
        if game.read(record+0x9d,2)==bytes([1,equipped]):
            break
    if game.read(record+0x9d,2)!=bytes([1,equipped]):
        game.click((431,626))
    time.sleep(.35)
    screenshot(folder/"hud.png",(0,600,1024,168))
    assert game.read(record+0x9d,2)==bytes([1,equipped])
    x,y=game.screen(game.unit(slot)["feet"])
    if skill==59:
        x+=128
    rect=(x-80,y-96,160,140)
    assert 0<=rect[0]<=864 and 0<=rect[1]<=628
    screenshot(folder/"before.png",rect)
    game.move((x,y))
    start=game.clock()
    game.u.mouse_event(8,0,0,0,0)
    try:
        time.sleep(.06)
    finally:
        game.u.mouse_event(16,0,0,0,0)
    game.move((720,400))
    rows=[]
    changes=[]
    statuses=[]
    draws=[]
    base=game.ctrl+0x80aec
    work=base+slot*0x520
    deadline=time.monotonic()+15
    while time.monotonic()<deadline and game.clock()-start<(180 if skill==57 else 250):
        clock=game.clock()
        raw=game.read(work,0x520)
        state_word,count=struct.unpack("<II",game.read(game.ctrl+0x2e70c,8))
        if not draws or count!=draws[-1][1]:draws.append([clock,count,state_word])
        slots=[]
        for i in range(3):
            status=game.read(base+i*0x520+0x34,16)
            if status[0]==50 and status[4]==57:
                slots.append([i,status.hex(),game.unit(i)["cell"]])
        if not statuses or [v[0] for v in slots]!=[v[0] for v in statuses[-1][1]]:
            statuses.append([clock,slots])
        if skill==59:
            # 46BEB0 stores the originating attack packet on slot zero.
            marker=[raw[0xef], *struct.unpack_from("<2B", raw, 0xf0)]
            if not changes or marker!=changes[-1][-3:]:
                changes.append([clock,raw[0x290],*marker])
        state=[raw[0x290],raw[0x293],raw[4],*struct.unpack_from("<6h",raw,6)]
        if skill!=59 and (not changes or state!=changes[-1][1:]):
            changes.append([clock,*state])
        unit=game.unit(slot)
        mp=struct.unpack("<H",game.read(record+0x1c,2))[0]
        if not rows or clock-rows[-1][0]>=(1 if roster else 5):
            assert game.foreground()
            screenshot(folder/f"{clock}.png",(0,78,50,9) if roster else rect)
            rows.append([clock,game.clock(),unit["action"],mp])
        time.sleep(.002)
    assert min(row[-1] for row in rows)<=initial-{57:15,29:25,31:30,59:75}[skill],rows
    return dict(skill=skill,start=start,rect=rect,frames=rows,changes=changes,statuses=statuses,draws=draws)


def strikes(game, folder):
    game.drag_party()
    left,top,width,height=struct.unpack("<4i",game.read(0x7a2970,16))
    game.click((left+int(31.5*width/64),top+int(66.5*height/96)))
    time.sleep(.8)
    point=game.screen((31*32+16,66*16+8))
    assert 0<point[0]<1023 and 30<point[1]<590
    game.click(point,True)
    rows=[[],[],[]]
    last=time.monotonic()
    clock=game.clock()
    end=last+95
    while time.monotonic()<end:
        now=game.clock()
        if now!=clock:
            last=time.monotonic()
            clock=now
        elif time.monotonic()-last>.35:
            info=game.read(0x7d7c28,36)
            if info[4] and struct.unpack_from("<HH",info,32)==(1,51):
                game.click((702,487))
            else:game.click((512,336))
            last=time.monotonic()
        for i,series in enumerate(rows):
            raw=game.read(game.ctrl+0x80aec+i*0x520,0x294)
            state=[raw[0x290],raw[0x293]]
            if not series or series[-1][1:3]!=state:
                series.append([now,*state,*struct.unpack_from("<6h",raw,6),game.unit(i)["cell"]])
                if i==1 and state[0] in (6,8) and state[1] in (1,22,23):
                    x,y=game.screen(game.unit(i)["feet"])
                    if 80<=x<=944 and 96<=y<=546:screenshot(folder/f"{now}.png",(x-80,y-96,160,140))
        if any(sum(r[1:3]==[6,23] for r in series)>=5 for series in rows):break
        time.sleep(.004)
    return rows


if __name__=="__main__":
    stage=Path(__file__).resolve().parent
    label=sys.argv[1]
    assert stage.parent==ROOT and label.isalnum()
    folder=stage/label
    folder.mkdir()
    try:
        skill=59 if label.startswith("storm") else 29 if label.startswith("restore") else 31 if label.startswith("heal") else 57
        observe(stage,folder,False,field_probe=lambda game:strikes(game,folder) if label.startswith("strike") else cast(game,folder,skill,label.startswith("roster")))
    except Exception:
        (folder/"error.txt").write_text(traceback.format_exc(),encoding="utf8")
        raise
    finally:
        with ZipFile(stage/(label+".zip"),"x",ZIP_DEFLATED) as z:
            for file in folder.iterdir():
                z.write(file,file.name)
