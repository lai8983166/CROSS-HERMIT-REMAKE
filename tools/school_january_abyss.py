"""Extract T0048's distinct per-floor initializers and wave parameters."""
import hashlib
import json
import struct

from tools.school_adventure_scene_rules import source_filenames
from tools.tactics_exit_emulation import ROOT, SOURCE, SOURCE_SHA256
from tools.ybc32_disasm import parse


def catalog():
    image = SOURCE.read_bytes()
    assert hashlib.sha256(image).hexdigest() == SOURCE_SHA256
    filename, _ = source_filenames(image, 48)
    raw = (ROOT / 'CROSS HERMIT/CROSS HERMIT/DATA/TACTICS/SCRIPT' / filename).read_bytes()
    start = next(pc for block, sub, pc, _ in parse(raw) if block == 0 and sub == 1)
    starts = {}
    commands = []
    pc = start
    while True:
        op, size = struct.unpack_from('<HH', raw, pc)
        values = [x & 0xffff for x in struct.unpack_from('<'+'I'*((size-4)//4), raw, pc+4)]
        if op == 8 and values[1] == 1 and 48 <= values[2] < 68:
            starts[values[2]] = start + values[3]
        commands.append((pc,op,values))
        if op == 19:
            break
        pc += size
    assert list(starts) == list(range(48,68))
    floors = {}
    for sid, begin in starts.items():
        fields, wave_slots, bosses = {}, [], []
        mode = None
        for offset, op, args in commands:
            if not begin <= offset < starts.get(sid+1,pc):
                continue
            if op == 163:
                fields[args[2]] = args[0]
            elif op == 164:
                mode = args[0]
            elif op == 124:
                wave_slots.append((args[0],args[2],args[3]))
            elif op == 112:
                bosses.append(args[1:])
        count, = struct.unpack_from('<h',image,0x1ff8b8+2*mode)
        assert (mode,count,len(bosses)) in [(0,1,1),(1,1,3),(2,3,3)]
        waves = [dict(slot=k,sub=sub,due=due,delay=[fields[k],fields[k+4]],cell=[fields[k+8],fields[k+12]]) for k,sub,due in wave_slots]
        floors[str(sid)] = dict(target_count=count,target_cells=bosses,waves=waves)
    return dict(script_sha256=hashlib.sha256(raw).hexdigest(),floors=floors)


if __name__ == '__main__':
    out = ROOT/'prototype/data/school_january_abyss.json'
    out.write_bytes((json.dumps(catalog(),separators=(',',':'))+'\n').encode())
    print(hashlib.sha256(out.read_bytes()).hexdigest())
