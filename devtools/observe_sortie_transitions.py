"""Bounded 128x96 selector changes in the qualified original-game guest."""
import ctypes as C
from ctypes import wintypes as W
import hashlib
from pathlib import Path
import struct
import sys
import time
from zipfile import ZipFile, ZIP_DEFLATED

from compare_sortie_native import Game, ROOT, observe


def sample(game):
    u, g = C.windll.user32, C.windll.gdi32
    u.GetDC.restype = g.CreateCompatibleDC.restype = g.CreateDIBSection.restype = g.SelectObject.restype = W.HANDLE
    info = struct.pack("<IiiHHIIiiII",40,128,-96,1,32,0,49152,0,0,0,0)
    bits = C.c_void_p()
    dc = W.HANDLE(u.GetDC(None))
    mem = W.HANDLE(g.CreateCompatibleDC(dc))
    bmp = W.HANDLE(g.CreateDIBSection(dc,info,0,C.byref(bits),None,0))
    old = W.HANDLE(g.SelectObject(mem,bmp))
    try:
        assert game.foreground()
        assert g.StretchBlt(mem,0,0,128,96,dc,0,0,1024,768,0xCC0020)
        g.GdiFlush()
        return C.string_at(bits,49152)
    finally:
        g.SelectObject(mem,old)
        g.DeleteObject(bmp)
        g.DeleteDC(mem)
        u.ReleaseDC(None,dc)


def run(stage,label):
    assert stage.parent==ROOT and label.isalnum()
    folder=stage/label
    folder.mkdir()
    click=Game.click
    rows=[]
    seen=set()
    with ZipFile(stage/(label+".zip"),"x",ZIP_DEFLATED) as archive:
        def record(game,point,right=False):
            if point not in [(502,378),(313,539),(400,640),(456,404)]:
                return click(game,point,right)
            start=time.monotonic()
            series=[]
            rows.append([point,series])
            while time.monotonic()-start<(12 if point==(456,404) else 4.5):
                raw=sample(game)
                key=hashlib.sha256(raw).hexdigest()[:16]
                series.append([round(1000*(time.monotonic()-start)),game.selector(),key])
                if key not in seen:
                    archive.writestr(key,raw)
                    seen.add(key)
                if len(series)==1:click(game,point,right)
                time.sleep(.035)
        Game.click=record
        try:
            observe(stage,folder,False,field_probe=lambda game:rows,wait_for_active=False)
        finally:
            Game.click=click
            archive.write(folder/"native.json","native.json")


if __name__=="__main__":
    run(Path(__file__).resolve().parent,sys.argv[1])
