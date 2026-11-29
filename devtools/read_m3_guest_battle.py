"""Read a bounded tactical snapshot from the qualified original-game guest."""
import argparse
import ctypes
from ctypes import wintypes
import hashlib
import json
from pathlib import Path
import struct
import sys
import time


def parse_units(work, records, controller):
    units = []
    for slot in range(250):
        w, r = slot*0x520, slot*176
        work_id, = struct.unpack_from('<h', work, w)
        if not work_id:
            continue
        pointer, = struct.unpack_from('<I', work, w+600)
        if pointer != controller+0xD0C2C+r:
            raise ValueError(f'Unverified record for work slot {slot}')
        role, = struct.unpack_from('<H', records, r+2)
        max_hp,hp = struct.unpack_from('<2h', records, r+0x14)
        max_mp,mp = struct.unpack_from('<2h', records, r+0x1A)
        units.append({'slot': slot, 'role': role, 'state': records[r+15],
                      'side':records[r+0xA4], 'work_id':work_id,
                      'action':work[w+0x290], 'hp': hp,'max_hp':max_hp,'mp':mp,'max_mp':max_mp,
                      'cell': list(work[w+1255:w+1257])})
    return units


def command_state(units, work, read, records=None, scene=None):
    """46F170 selected flag and 48DD60's first pending 16-byte unit command."""
    rows = []
    for unit in units:
        escort = scene == 31 and 235 <= unit["slot"] <= 237 and unit["role"] == 409 - unit["slot"]
        if unit["side"] != 0 or not (1 <= unit["role"] <= 45 or escort):
            continue
        at = unit["slot"] * 0x520
        head, = struct.unpack_from("<I", work, at + 0x518)
        pending = None
        if head:
            payload, = struct.unpack("<I", read(head + 8, 4))
            pending = read(payload, 16).hex()
        rows.append({"slot":unit["slot"], "role":unit["role"], "selected":work[at+0x28c],
                     "move_phase":work[at+0x293], "target_id":struct.unpack_from("<h",work,at+0x4ee)[0],
                     "target_cell":list(work[at+0x4f0:at+0x4f2]),"skill":struct.unpack_from("<h",work,at+0x4f2)[0],
                     "goal_pixels":list(struct.unpack_from("<hh",work,at+0x4d0)),
                     "first_pending_command":pending})
        if records is not None:
            at_record=unit["slot"]*176
            rows[-1].update(skill_mode=records[at_record+0x9d],selected_skill_slot=records[at_record+0x9e],
                            skill_slots=list(struct.unpack_from("<8H",records,at_record+0x84)))
    return rows


def controller_order_heads(ctrl, read):
    """48D5D0 transfers the UI queue into the queue consumed by 48CD90."""
    heads = {}
    for name, offset in (("ui", 0x2A80), ("dispatch", 0x1798)):
        head, = struct.unpack("<I", read(ctrl + offset + 0x10, 4))
        if head:
            payload, = struct.unpack("<I", read(head + 8, 4))
            packet = read(payload, 16)
            if read(ctrl + offset + 0x10, 4) == struct.pack("<I", head):
                heads[name] = packet.hex()
    return heads


def screen_positions(units, work, camera, hitboxes):
    """46FC20: world pixels minus viewport origin, including the 30-pixel top border."""
    positions = []
    for unit in units:
        if unit["state"]!=1:
            continue
        at = unit["slot"] * 0x520
        x,y = struct.unpack_from("<ii",work,at+0x2ec)
        xoff,yoff,width,height = struct.unpack_from("<4b",hitboxes,work[at+0x502]*4)
        px,py = (x>>16)-camera[0]+xoff,(y>>16)-camera[1]+30+yoff
        positions.append({"slot":unit["slot"],"screen":[px,py],"hit_radius":[width,height]})
    return positions


def sight_inputs(ctrl, read, work, records):
    """Bounded inputs of original 47E460, including its current list and map masks."""
    import base64
    import zlib

    areas = {}
    def keep(address, data):
        areas[str(address)] = base64.b64encode(zlib.compress(data)).decode("ascii")

    keep(ctrl+0x80AEC,work)
    keep(ctrl+0xD0C2C,records)
    count, = struct.unpack("<I",read(ctrl+0xDC8EC,4))
    if count>250:
        raise ValueError("Invalid sight candidate count")
    keep(ctrl+0xDC8EC,read(ctrl+0xDC8EC,4+count*4))
    keep(ctrl+0x115AAC,read(ctrl+0x115AAC,256))
    map_ctrl = ctrl+0x3D68
    keep(map_ctrl+0x2659C,read(map_ctrl+0x2659C,4))
    pointers = read(map_ctrl+8,33*4)
    keep(map_ctrl+8,pointers)
    sizes = read(0x59558C,66)
    for i,(ptr,) in enumerate(struct.iter_unpack("<I",pointers)):
        w,h = sizes[i*2:i*2+2]
        if not (ptr and 0<w<=65 and 0<h<=65):
            raise ValueError("Invalid original map mask")
        keep(ptr,read(ptr,w*h))
    return {"controller":ctrl,"regions":areas}


def track_member(read, ctrl, task, slot, role, until):
    """Sample one unit without reading a whole battle for each tactical clock."""
    work = ctrl + 0x80AEC + 0x520*slot
    record = ctrl + 0xD0C2C + 176*slot
    if struct.unpack("<I",read(work+600,4))[0]!=record or struct.unpack("<H",read(record+2,2))[0]!=role:
        raise ValueError("Unexpected tracked original unit")
    clock_address = ctrl+0x2E6F8
    rows = []
    previous = -1
    deadline = time.monotonic()+120
    while previous<until:
        clock, = struct.unpack("<i",read(clock_address,4))
        if clock!=previous:
            if not 0<=clock<=until or (not rows and clock!=0):
                raise ValueError("Tracker missed its opening or final clock")
            position = list(struct.unpack("<ii",read(work+0x2ec,8)))
            cell = list(read(work+1255,2))
            hp, = struct.unpack("<h",read(record+0x16,2))
            waypoint = struct.unpack("<8h",read(work+0x4d0,16))
            if struct.unpack("<i",read(clock_address,4))[0]==clock:
                rows.append([clock,*cell,hp,*position,*waypoint])
                previous=clock
        if struct.unpack("<I",read(0x7A49F4,4))[0]!=task or time.monotonic()>deadline:
            raise ValueError("Original tracking interval interrupted")
        time.sleep(.002)
    return {"slot":slot,"role":role,"columns":["clock","x","y","hp","fixed_x","fixed_y","goal_x","goal_y","segment_start_x","segment_start_y",
            "segment_end_x","segment_end_y","next_pixel_x","next_pixel_y"],"rows":rows}


def first_score_credit(read, ctrl, task):
    """Keep the preceding HP changes and the first observed player kill/credit."""
    from collections import deque
    changes = deque(maxlen=80)
    previous = None
    last_clock = -1
    max_gap = 0
    samples = 0
    deadline = time.monotonic()+420
    while time.monotonic()<deadline:
        if struct.unpack("<I", read(0x7A49F4,4))[0]!=task:
            raise ValueError("Tactical task ended before score credit")
        stamp = read(ctrl+0x2E6F8,4)
        clock, = struct.unpack("<i",stamp)
        if previous is None and clock!=0:
            raise ValueError("Score tracker requires the opening clock")
        if clock!=last_clock:
            raw = read(ctrl+0xD0C2C,250*176)
            if read(ctrl+0x2E6F8,4)!=stamp:
                continue
            current = {}
            credits = []
            for slot in range(250):
                base = slot*176
                if struct.unpack_from("<h",raw,base+0x14)[0]<=0:
                    continue
                role, = struct.unpack_from("<H",raw,base+2)
                hp, = struct.unpack_from("<h",raw,base+0x16)
                count, credit = struct.unpack_from("<hh",raw,base+0xaa)
                row = [role,hp,raw[base+15],count,credit]
                current[slot] = row
                if previous is not None and previous.get(slot)!=row:
                    changes.append([clock,slot,previous.get(slot),row])
                if slot<19 and (count or credit):
                    credits.append([slot,*row])
            if credits and previous is None:
                raise ValueError("Opening already has score credit")
            max_gap = max(max_gap,clock-last_clock)
            samples += 1
            if credits:
                return {"clock":clock,"last_sample":last_clock,"samples":samples,"max_gap":max_gap,
                        "credits":credits,"row_fields":["role","hp","state","count_aa","contribution_ac"],
                        "changes":list(changes)}
            previous,last_clock=current,clock
        time.sleep(.005)
    raise TimeoutError("No player credit within score observation budget")


def wave_positions(read, ctrl, task):
    """Observe group 12 and the credited student without retaining full work tables."""
    slots = [14,*range(173,179)]
    last = {}
    rows = []
    previous_clock = -1
    deadline = time.monotonic()+380
    while time.monotonic()<deadline:
        if struct.unpack("<I",read(0x7A49F4,4))[0]!=task:
            raise ValueError("MAP44 ended during wave observation")
        stamp = read(ctrl+0x2E6F8,4)
        clock, = struct.unpack("<i",stamp)
        if previous_clock<0 and clock!=0:
            raise ValueError("Opening clock missed")
        if clock!=previous_clock:
            current = {}
            for slot in slots:
                address = ctrl+0xD0C2C+slot*176
                record = read(address,176)
                if slot!=14 and record[15]!=1:continue
                work = read(ctrl+0x80AEC+slot*0x520,0x520)
                role, = struct.unpack_from("<H",record,2)
                if role!=(14 if slot==14 else 305) or struct.unpack_from("<I",work,600)[0]!=address:
                    raise ValueError("Unexpected MAP44 unit identity")
                hp, = struct.unpack_from("<h",record,0x16)
                target, = struct.unpack_from("<h",work,0x4ee)
                current[slot] = [role,hp,record[15],*work[1255:1257],work[0x290],work[0x293],target]
            if read(ctrl+0x2E6F8,4)!=stamp:continue
            for slot,row in current.items():
                if last.get(slot)!=row:rows.append([clock,slot,*row])
            last,previous_clock=current,clock
            progress_at=time.monotonic()
        elif clock>10000 and time.monotonic()-progress_at>8:break
        if clock>=16000:break
        time.sleep(.012)
    if previous_clock<10000:raise ValueError("Wave observation too short")
    return {"last_clock":previous_clock,"columns":["clock","slot","role","hp","state","x","y","action","phase","target_slot"],"rows":rows}


def observe(pid, scene, game, include_commands=False, at_clock=None, timeout=60, sight=False, track=None, score_credit=False, track_wave=False):
    kernel = ctypes.windll.kernel32
    kernel.OpenProcess.restype = wintypes.HANDLE
    handle = kernel.OpenProcess(0x1010, False, pid)
    if not handle:
        raise ctypes.WinError()
    h = wintypes.HANDLE(handle)

    def read(address, size):
        buf = ctypes.create_string_buffer(size)
        got = ctypes.c_size_t()
        if not kernel.ReadProcessMemory(h, ctypes.c_void_p(address), buf, size, ctypes.byref(got)) or got.value!=size:
            raise ctypes.WinError()
        return buf.raw

    def word(address):
        return struct.unpack('<I', read(address, 4))[0]

    try:
        name = ctypes.create_unicode_buffer(1024)
        capacity = wintypes.DWORD(len(name))
        if not kernel.QueryFullProcessImageNameW(h, 0, name, ctypes.byref(capacity)):
            raise ctypes.WinError()
        if Path(name.value).resolve()!=game.resolve() or hashlib.sha256(game.read_bytes()).hexdigest()!='030dca584a3a0b20751a72609f7acc823e8d79d820cebf1fcde8be6a791a9df7':
            raise ValueError('Original executable identity mismatch')
        task = word(0x7A49F4)
        ctrl = task+0x190
        if not task or word(task)!=0x59A430 or word(ctrl+0x117C38)!=task:
            raise ValueError('Original tactical task is not active')
        if struct.unpack('<h',read(0x7F4488,2))[0]!=scene:
            raise ValueError('Unexpected original tactical scene')
        if track is not None:
            return {"scene":scene,"date":list(struct.unpack("<hh",read(0x7A528E,4))),**track_member(read,ctrl,task,*track)}
        if score_credit:
            return {"scene":scene,"date":list(struct.unpack("<hh",read(0x7A528E,4))),**first_score_credit(read,ctrl,task)}
        if track_wave:
            return {"scene":scene,"date":list(struct.unpack("<hh",read(0x7A528E,4))),**wave_positions(read,ctrl,task)}
        deadline = time.monotonic() + timeout
        if at_clock is not None:
            while True:
                if word(0x7A49F4)!=task:
                    raise ValueError("Original tactical task ended before the requested clock")
                elapsed, = struct.unpack("<i",read(ctrl+0x2E6F8,4))
                if elapsed > at_clock:
                    raise ValueError(f"Requested clock {at_clock} already passed at {elapsed}")
                if elapsed == at_clock:
                    break
                if time.monotonic() >= deadline:
                    raise TimeoutError(f"Original clock did not reach {at_clock}")
                time.sleep(.002 if at_clock-elapsed<8 else .02)
        for _ in range(20):
            clock=read(ctrl+0x2E6F4,12)
            if at_clock is not None and struct.unpack_from("<i",clock,4)[0]!=at_clock:
                raise ValueError(f"Original clock moved beyond requested sample {at_clock}")
            work=read(ctrl+0x80AEC,250*0x520)
            records=read(ctrl+0xD0C2C,250*176)
            if read(ctrl+0x2E6F4,12)!=clock or word(0x7A49F4)!=task:
                continue
            units = parse_units(work,records,ctrl)
            extra = {}
            if sight:
                extra["sight_inputs"]=sight_inputs(ctrl,read,work,records)
            if include_commands:
                try:
                    extra["controller_order_heads"] = controller_order_heads(ctrl,read)
                    extra["command_state"] = command_state(units,work,read,records,scene)
                    camera = struct.unpack("<hh",read(ctrl+0x2a30e,4))
                    boxes = read(0x615e5c,4*(1+max((work[u["slot"]*0x520+0x502] for u in units),default=0)))
                    active,kind,x,y,target=struct.unpack("<BBhhh",read(ctrl+0x3098c,8))
                    extra["cursor"]={"active":active,"kind":kind,"cell":[x,y],"target":target,
                                     "world_pixels":list(struct.unpack("<hh",read(ctrl+0x2a34c,4)))}
                    extra["camera"] = list(camera)
                    extra["minimap_rect"] = list(struct.unpack("<4i",read(0x7A2970,16)))
                    extra["screen_positions"] = screen_positions(units,work,camera,boxes)
                    if read(ctrl+0x2a30e,4)!=struct.pack("<hh",*camera):
                        continue
                except OSError:
                    if read(ctrl+0x2E6F4,12)!=clock:
                        continue
                    raise
            if read(ctrl+0x2E6F4,12)==clock and word(0x7A49F4)==task:
                remaining,elapsed,limit=struct.unpack('<3i',clock)
                return {'scene':scene,'date':list(struct.unpack('<hh',read(0x7A528E,4))),
                        'remaining':remaining,'elapsed':elapsed,'limit':limit,
                        'units':units, **extra}
        raise ValueError('Tactical clock changed during all samples')
    finally:
        kernel.CloseHandle(h)


if __name__=='__main__':
    root=Path('C:/ChaomofaWorker')
    sys.path.insert(0,str(root/'project'))
    from devtools.native_input_isolation import require_qualified_guest
    require_qualified_guest()
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('pid',type=int)
    parser.add_argument('scene',type=int)
    parser.add_argument('--departure-sha256', help='verify the last original school save exported by this guest')
    parser.add_argument('--sight',action='store_true',help='capture bounded original sight inputs')
    parser.add_argument('--commands',action='store_true',help='record selected students, movement goals and pending commands')
    parser.add_argument("--at-clock",type=int,help="wait in the guest for this exact tactical clock")
    parser.add_argument("--clock-series",type=int,nargs="+",help="capture party slots at successive command clocks into a new JSONL file")
    parser.add_argument("--track-member",nargs=3,type=int,metavar=("SLOT","ROLE","LAST_CLOCK"))
    parser.add_argument("--first-score-credit",action="store_true",help="capture the first observed MAP44 player credit and preceding HP changes")
    parser.add_argument("--group12-positions",action="store_true",help="track MAP44 group 12 and student 14 through their combat window")
    args=parser.parse_args()
    if args.first_score_credit or args.group12_positions:
        if args.first_score_credit and args.group12_positions or args.scene!=44 or not args.departure_sha256 or args.track_member or args.clock_series or args.at_clock is not None or args.commands or args.sight:
            parser.error("wave and score tracking require a pinned MAP44 departure and exclusive observation")
    if args.track_member and (not args.departure_sha256 or args.clock_series or args.at_clock is not None or args.commands or args.sight or not 0<=args.track_member[0]<250 or not 0<args.track_member[2]<=4500):
        parser.error("member tracking requires a pinned departure and a bounded interval")
    if args.clock_series and (args.at_clock is not None or args.sight or args.commands or not args.departure_sha256
            or min(args.clock_series)<0 or sorted(set(args.clock_series))!=args.clock_series):
        parser.error("a clock series requires a departure hash and strictly increasing nonnegative clocks")
    if args.at_clock is not None and args.at_clock<0:parser.error("clock must be nonnegative")
    game=root/'project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT/CROSS HERMIT.EXE'
    output=root/'m3-battle-sample.json'
    if args.departure_sha256:
        digest=hashlib.sha256((root/'m3-export.sav').read_bytes()).hexdigest()
        if digest!=args.departure_sha256:
            raise ValueError('Guest school checkpoint differs from the requested departure')
    if args.clock_series:
        series=root/f"m3-party-{args.departure_sha256}-{args.clock_series[0]}.jsonl"
        with series.open("x",encoding="utf8") as stream:
            for clock in args.clock_series:
                sample=observe(args.pid,args.scene,game,at_clock=clock)
                sample["exported_school_sha256"]=digest
                sample["units"]=[u for u in sample["units"] if u["slot"]<20]
                stream.write(json.dumps(sample,separators=(",",":"))+"\n")
                stream.flush()
        sys.exit(0)
    if args.first_score_credit or args.group12_positions:
        output=root/('m3-first-credit-44.json' if args.first_score_credit else 'm3-group12-positions.json')
        if output.exists():raise FileExistsError(output)
    sample=observe(args.pid,args.scene,game,args.commands,args.at_clock,sight=args.sight,track=args.track_member,score_credit=args.first_score_credit,track_wave=args.group12_positions)
    if args.departure_sha256:
        sample['exported_school_sha256']=digest
    output.write_text(json.dumps(sample,separators=(',',':')),encoding='utf8')
