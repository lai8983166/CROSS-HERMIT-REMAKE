"""Probe native spell dispatch and MP on original MAP02 without modifying the battle."""
import struct
import time
from compare_sortie_native import wait_for


def observe_skills(game, report):
    def read_mp(slot):
        return int.from_bytes(game.read(game.ctrl+0xd0c2c+slot*176+0x1c,2),"little")
    def ready_panel(slot):
        if game.word(game.ctrl+0x108b50)!=1:return False
        owner=game.word(game.ctrl+0x108b60)
        return owner and game.word(owner+0x258)==game.ctrl+0xd0c2c+slot*176
    def state(slot):
        return list(game.read(game.ctrl+0xd0c2c+slot*176+0x9d,3))
    def cast(slot, equipped, skill, cost):
        game.click((26,56+57*slot))
        wait_for(lambda:ready_panel(slot),5)
        time.sleep(.45)
        left,top,w,h=struct.unpack('<4i',game.read(0x7a2970,16))
        x,y=game.unit(slot)['cell']
        game.click((left+int((x+.5)*w/96),top+int((y+.5)*h/144)))
        time.sleep(.5)
        report.setdefault("hud",[]).append(["before-slot",slot,state(slot)])
        game.click(([480,518][equipped],626))
        time.sleep(.35)
        report["hud"].append(["left-slot",slot,state(slot)])
        if slot==0:
            # 412390 recognizes two left presses at the same location.
            game.click(([480,518][equipped],626))
            game.click(([480,518][equipped],626))
            time.sleep(.3)
            report["hud"].append(["double-slot",slot,state(slot)])
        else:
            game.click((431,626))
            time.sleep(.3)
            report["hud"].append(["left-sword",slot,state(slot)])
        assert state(slot)[:2]==[1,equipped]
        if skill!=57:x-=2
        point=game.screen((32*x+16,16*y+8))
        report["trial"]=dict(slot=slot,skill=skill,cell=[x,y],point=point,camera=game.camera(),clock=game.clock(),mp=read_mp(slot))
        before=read_mp(slot)
        game.move(point)
        time.sleep(.06)
        start=game.clock()
        observations=[]
        last=None
        def sample():
            nonlocal last
            unit=game.unit(slot)
            values=(unit['action'],read_mp(slot))
            if last!=values:
                observations.append(dict(clock=game.clock(),action=values[0],mp=values[1],feet=unit['feet']))
                last=values
            return values[1]
        sample()
        game.u.mouse_event(8,0,0,0,0)
        try:
            end=time.monotonic()+.09
            while time.monotonic()<end:
                sample()
                time.sleep(.004)
        finally:game.u.mouse_event(16,0,0,0,0)
        deadline=time.monotonic()+5
        while sample()>before-cost and time.monotonic()<deadline:time.sleep(.006)
        after=read_mp(slot)
        report["observations"].append(dict(role=game.unit(slot)['role'],slot=equipped,skill=skill,cell=[x,y],before=before,after=after,clock=game.clock(),click_clock=start,states=observations,after_hud=state(slot)))
        assert before-after==cost,(before,after,cost)
    cast(0,0,57,15)
    cast(2,0,29,25)
