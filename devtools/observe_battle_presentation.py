"""Bounded MAP01 reference crops from the isolated guest's actual battle window."""
from pathlib import Path
import struct
import sys
import time
import traceback
from zipfile import ZipFile, ZIP_DEFLATED
from compare_sortie_native import ROOT, observe, screenshot


def barrier(game, folder):
    game.click((26,56))
    time.sleep(.7)
    for i in range(3):
        game.click((480,626))
        if game.read(game.ctrl+0xd0c2c+0x9d,2)==bytes([1,0]):
            break
    if game.read(game.ctrl+0xd0c2c+0x9d,2)!=bytes([1,0]):
        game.click((431,626))
    time.sleep(.35)
    screenshot(folder/"hud.png",(0,600,1024,168))
    assert game.read(game.ctrl+0xd0c2c+0x9d,2)==bytes([1,0])
    x,y=game.screen(game.unit(0)["feet"])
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
    work=game.ctrl+0x80aec
    deadline=time.monotonic()+9
    while time.monotonic()<deadline and game.clock()-start<180:
        clock=game.clock()
        raw=game.read(work,0x294)
        state=[raw[0x290],raw[0x293],raw[4],*struct.unpack_from("<6h",raw,6)]
        if not changes or state!=changes[-1][1:]:
            changes.append([clock,*state])
        unit=game.unit(0)
        mp=struct.unpack("<H",game.read(game.ctrl+0xd0c2c+0x1c,2))[0]
        if not rows or clock-rows[-1][0]>=5:
            assert game.foreground()
            screenshot(folder/f"{clock}.png",rect)
            rows.append([clock,game.clock(),unit["action"],mp])
        time.sleep(.002)
    assert rows[-1][-1]==430,rows
    return dict(start=start,rect=rect,frames=rows,changes=changes)


if __name__=="__main__":
    stage=Path(__file__).resolve().parent
    label=sys.argv[1]
    assert stage.parent==ROOT and label.isalnum()
    folder=stage/label
    folder.mkdir()
    try:
        observe(stage,folder,False,field_probe=lambda game:barrier(game,folder))
    except Exception:
        (folder/"error.txt").write_text(traceback.format_exc(),encoding="utf8")
        raise
    finally:
        with ZipFile(stage/(label+".zip"),"x",ZIP_DEFLATED) as z:
            for file in folder.iterdir():
                z.write(file,file.name)
