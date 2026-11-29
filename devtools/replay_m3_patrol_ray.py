"""Run the original MAP44 patrol ray selector with explicitly supplied occupied cells."""
import argparse
import hashlib
import json
import struct
from pathlib import Path

from tools.battle_pathfinding_emulation import PathMachine, OBJECT, HEADER, TERR, OCC, PACKET
from tools.school_formation_placement_catalog import source_catalog


def patrol_ray(cell, direction, mode, occupied):
    case = dict(name="map44-ray", grid=["0"], occupied=[], start=[0,0], goal=[0,0],
                kind="ray", avoid=True, direction=direction, mode=mode)
    machine = PathMachine(case)
    raw = (Path(__file__).resolve().parents[1]/"CROSS HERMIT/CROSS HERMIT/DATA/TACTICS/MAP/MAP44.BIN").read_bytes()
    if hashlib.sha256(raw).hexdigest()!="f03e262b4c24dcc12798cd9e2d164c21d1cbcf31b429a3d65fbcacab0075cd9d":
        raise ValueError("unexpected MAP44 terrain grid")
    width,height = struct.unpack_from("<HH",raw,4)
    machine.uc.mem_map(HEADER+0x7000,0xe000)
    machine.uc.mem_map(OCC+0x3000,0x4000)
    machine.put(OBJECT+0x48,width)
    machine.put(OBJECT+0x4c,height)
    machine.uc.mem_write(HEADER,raw)
    machine.uc.mem_write(TERR,bytes.fromhex(source_catalog()["terrain_hex"]))
    for x,y in occupied:
        if not (0<=x<width and 0<=y<height):raise ValueError("occupancy outside MAP44")
        machine.put(OCC+1+(y*width+x)*2,1,"B")
    result = machine.call(0x438ba0,(*cell,direction,PACKET,mode,1))
    if not result["result"]:return None
    return list(struct.unpack("<hh",machine.uc.mem_read(PACKET+0x18,4)))


if __name__=="__main__":
    from devtools.replay_m3_map44_idle import replay

    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture",type=Path)
    args=parser.parse_args()
    sample=json.loads(args.capture.read_bytes())
    cells={u["slot"]:u["cell"] for u in sample["units"] if u["state"]==1}
    for row in replay(sample,100,True):
        for entry in row.get("roam_inputs",[]):
            occupied=[p for slot,p in cells.items() if slot!=entry["slot"]]
            goal=patrol_ray(entry["cell"],entry["direction"],entry["movement"],occupied)
            print(json.dumps(dict(clock=row["clock"],slot=entry["slot"],start=entry["cell"],
                                  direction=entry["direction"],goal_with_opening_occupancy=goal)))
