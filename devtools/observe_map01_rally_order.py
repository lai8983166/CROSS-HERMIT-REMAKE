"""Sample the original MAP01 map allocator and unit work across the three historical rallies."""
from pathlib import Path
import struct
import sys
import time
import traceback
from zipfile import ZIP_DEFLATED, ZipFile

from compare_sortie_native import ROOT, observe, wait_for

ACTIONS = [(252,(34,22)), (414,(31,22)), (1096,(32,19)), (1782,(31,23)), (2452,(30,25))]
SLOTS = 250
WORK = 0x520


def actors(game, count=SLOTS):
    work = game.read(game.ctrl + 0x80aec, count*WORK)
    records = game.read(game.ctrl + 0xd0c2c, count*176)
    result = {}
    for slot in range(count):
        i, j = slot * WORK, slot * 176
        role, = struct.unpack_from("<H", records, j+2)
        if role in (0,65535):
            continue
        x, y = struct.unpack_from("<ii", work, i+0x2ec)
        row = [role,records[j+15],records[j+0xa2],work[i+0x290],work[i+0x293],
               *work[i+0x4e7:i+0x4e9], *struct.unpack_from("<8h",work,i+0x4cc), x>>16,y>>16]
        result[slot] = row
    return result


def contact(game, table, width):
    work = game.read(game.ctrl + 0x80aec, 3*WORK)
    units = []
    for slot in range(3):
        i = slot*WORK
        units.append([*struct.unpack_from("<ii",work,i+0x2ec), *struct.unpack_from("<10h",work,i+0x4cc),
                      *work[i+0x4e7:i+0x4eb],work[i+0x290],work[i+0x293]])
    occupancy = [game.read(table+2*(y*width+x)+1,1)[0] for x,y in [(31,24),(30,25)]]
    return [units,occupancy]


def sample(game, actions, contacts=False, blocked=False):
    if actions:
        game.drag_party()
    else:
        # The scene selector becomes valid before its unit work and clock are initialized.
        wait_for(lambda: game.clock() < 90 and game.word(game.ctrl+0x80aec+0x258) == game.ctrl+0xd0c2c, 35)
    counter = game.ctrl + 0x3d68 + 0x263c4
    out = dict(columns=["character","state","route","action","phase","cx","cy","rx","ry","gx","gy",
                        "way_x","way_y","next_x","next_y","foot_x","foot_y"],
               actions=[],changes=[],stops=[],gaps=[],patrol=[],ai_start=[])
    if blocked:
        out["player_targets"] = []
        out["route_packets"] = []
    if contacts:
        out["contacts"] = []
        map_base = game.ctrl+0x3d68
        width, = struct.unpack("<h",game.read(game.word(map_base+0x2659c)+4,2))
        table = game.word(game.word(map_base+0x265a0))
        assert width == 64 and table
    previous = {}
    last_tick = -1
    last_count = None
    start = time.monotonic()
    last_motion = start
    button = False
    release_at = 0.
    seen = 0
    trailing = -10
    try:
        while time.monotonic()-start < 145:
            now = time.monotonic()
            if button and now >= release_at:
                game.u.mouse_event(16,0,0,0,0)
                button = False
            tick = game.clock()
            if contacts and (2450 <= tick <= 2482 or 2515 <= tick <= 2535):
                row = [tick,*contact(game,table,width)]
                if tick == game.clock() and (not out["contacts"] or row != out["contacts"][-1]):
                    out["contacts"].append(row)
            if blocked and (250 <= tick <= 260 or 1449 <= tick <= 1460 or tick in (320,360,413,1518,1558,1611)):
                raw = game.read(game.ctrl+0x80aec,3*WORK)
                packets=[]
                for slot in range(3):
                    i=slot*WORK
                    packets.append([list(struct.unpack_from("<ii",raw,i+0x2ec)),
                                    raw[i+0x4cc:i+0x4e0].hex(),raw[i+0x30c:i+0x324].hex(),
                                    raw[i+0x3f8:i+0x40c].hex()])
                if tick == game.clock():
                    if out["route_packets"] and out["route_packets"][-1][0]==tick:
                        out["route_packets"][-1][1]=packets
                    else:out["route_packets"].append([tick,packets])
            if tick == last_tick:
                if now-last_motion > .45:
                    info = game.read(0x7d7c28,36)
                    if tick == 0 and not actions:
                        game.click((702,487))
                        game.click((512,336))
                    elif info[4] and struct.unpack_from("<HH",info,32)==(1,51):
                        game.click((702,487))
                    last_motion = now
                time.sleep(.001)
                continue
            if seen < len(actions) and tick >= actions[seen][0]:
                cell = actions[seen][1]
                point = game.screen((32*cell[0]+16,16*cell[1]+8))
                game.move(point)
                old = [game.unit(s) for s in range(3)]
                assert all(u["selected"] for u in old)
                out["actions"].append(dict(clock=game.clock(),cell=cell,before=[u["cell"] for u in old]))
                game.u.mouse_event(8,0,0,0,0)
                button,release_at = True, now+.075
                seen += 1
            first = game.read(counter,1)[0]
            state = actors(game, 3 if blocked else SLOTS)
            if tick != game.clock() or first != game.read(counter,1)[0]:
                continue
            if last_tick >= 0 and tick-last_tick > 1:
                out["gaps"].append([last_tick,tick])
            if not actions and tick in (0,1,2,4,8,16,24,40,60,80):
                fields=[]
                for slot,row in state.items():
                    if row[1]!=1 or row[2] not in (2,3,4,5):continue
                    base=game.ctrl+0x80aec+slot*WORK
                    fields.append([slot,row[2],game.read(base+0x290,0x58).hex(),
                                   list(struct.unpack("<ii",game.read(base+0x2ec,8)))])
                if tick==game.clock():out["ai_start"].append([tick,fields])
            if blocked and seen and all(slot in state for slot in range(3)):
                line = [[a[3],a[4],*a[7:11]] for a in (state[slot] for slot in range(3))]
                if not out["player_targets"] or out["player_targets"][-1][1] != line:
                    out["player_targets"].append([tick,line])
            if seen and "consumed" not in out["actions"][-1]:
                action = out["actions"][-1]
                cx,cy = action["cell"]
                center = [cx*32+16, cy*16+8]
                if all(s in state and state[s][7:9] == center for s in range(3)):
                    action["consumed"] = tick
            if last_count is None:
                out["opening"] = [tick, first, state]
            for slot,row in state.items():
                prior = previous.get(slot)
                if row[2] in (2,3,4,5) and row[1] == 1 and (prior is None or prior[1:15] != row[1:15]):
                    out["patrol"].append([tick,slot,*row[1:]])
            if last_count is not None and first != last_count:
                trailing = tick+2
                out["changes"].append(dict(clock=tick, previous_clock=last_tick, counter=[last_count,first], rows=[]))
            if tick <= trailing:
                rows = out["changes"][-1]["rows"]
                for s in sorted(previous.keys() | state.keys()):
                    a,b = previous.get(s),state.get(s)
                    if a != b and (a is None or b is None or a[:15]!=b[:15]):
                        rows.append([tick,s,a,b])
            if any(tick >= end and (last_tick < end) for end in [1000,1670,2400,3050]):
                out["stops"].append([tick,first,[list(u["cell"]) for u in (game.unit(s) for s in range(3))]])
            previous, last_count, last_tick = state,first,tick
            last_motion = now
            if tick >= 3050:
                assert len(out["actions"]) == len(actions) and len(out["stops"]) == 4
                if blocked:
                    return {k:out[k] for k in ("actions","stops","player_targets","route_packets")}
                if contacts:
                    return {k:out[k] for k in ("actions","stops","contacts")}
                return out
    finally:
        if button:game.u.mouse_event(16,0,0,0,0)
    raise TimeoutError(f"MAP01 clock stopped at {last_tick}")


if __name__=="__main__":
    stage = Path(sys.argv[1]).resolve()
    label = sys.argv[2]
    assert stage.parent == ROOT and label.isalnum()
    run=stage/label
    run.mkdir()
    try:
        actions = ACTIONS[1:] if "--no-warmup" in sys.argv[3:] else ACTIONS
        if "--idle" in sys.argv[3:]:actions=[]
        blocked = "--blocked" in sys.argv[3:]
        if blocked:actions=[(252,(34,22)), (1450,(28,24))]
        observe(stage,run,False,field_probe=lambda game: sample(game, actions, "--contacts" in sys.argv[3:], blocked), wait_for_active=bool(actions))
    except Exception:
        (run/"error.txt").write_text(traceback.format_exc(),encoding="utf8")
        raise
    finally:
        with ZipFile(stage/(label+".zip"),"x",ZIP_DEFLATED) as archive:
            for file in run.iterdir():archive.write(file,file.name)
