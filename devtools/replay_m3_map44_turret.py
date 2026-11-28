"""Replay original magical damage through effect selection, stopping at animation submission."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import struct
import zlib

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_ECX, UC_X86_REG_ESP, UC_X86_REG_EIP


def replay(sample, actor, target, seed, draws):
    if sample["scene"] != 44 or sample["date"] != [13, 2]:
        raise ValueError("expected January MAP44")
    units = {unit["slot"]: unit for unit in sample["units"] if unit["state"] == 1}
    if units[actor]["role"] != 389 or units[actor]["side"] == units[target]["side"]:
        raise ValueError("expected opposing target and turret")
    uc = Uc(UC_ARCH_X86, UC_MODE_32)
    pages = set()
    def put(address, data):
        for page in range(address & ~4095, address+len(data), 4096):
            if page not in pages:
                uc.mem_map(page,4096)
                pages.add(page)
        uc.mem_write(address,data)

    image = (Path(__file__).resolve().parents[1]/"analysis/hermit_game.exe").read_bytes()
    digest = hashlib.sha256(image).hexdigest()
    if digest!="588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005":
        raise ValueError("Unexpected original image")
    put(0x400000,image)
    source = sample["sight_inputs"]
    ctrl = source["controller"]
    for address, data in source["regions"].items():
        put(int(address),zlib.decompress(base64.b64decode(data)))
    # The sight capture carries map masks. Supply the terrain inputs to 43B9E0
    # from the existing MAP44 export, using the original six-byte cell stride.
    catalog_path = Path(__file__).resolve().parents[1]/"prototype/assets/school_winter_44/catalog.json"
    catalog = json.loads(catalog_path.read_bytes())
    scene = catalog["scenes"]["44"]
    width,height = scene["cell_size"]
    layout = bytearray(16+6*width*height)
    struct.pack_into("<hh",layout,4,width,height)
    layout[16::6] = bytes(cell[0] for cell in scene["cells"])
    map_ctrl = ctrl+0x3d68
    put(map_ctrl+0x2659c,struct.pack("<I",0x68000000))
    put(0x68000000,bytes(layout))
    table = catalog["attack_rules"]["terrain_modifiers"]
    terrain = bytearray(len(table)*76)
    for tile, modes in enumerate(table):
        for mode in range(4):
            struct.pack_into("<iii",terrain,tile*76+16+mode*16,*modes[mode][:3])
    put(map_ctrl+0x8c, struct.pack("<I",0x68100000))
    put(0x68100000,bytes(terrain))
    work = ctrl+0x80aec
    stack, end = 0x70008000, 0x70010000
    put(stack-32768, bytes(32768))
    packet = stack+256
    put(packet, struct.pack("<HBBHBBI",0,actor,target,489,0,0,0))
    put(ctrl+0x2e70c, struct.pack("<II",seed,draws))
    put(stack, struct.pack("<IIII",end,work+actor*0x520,work+target*0x520,packet))
    calls = []
    def trace(machine, address, size, unused):
        sp = machine.reg_read(UC_X86_REG_ESP)
        ret, = struct.unpack("<I",machine.mem_read(sp,4))
        if address==0x467e00:
            calls.append({"random_return_address":hex(ret)})
        else:
            args=struct.unpack("<6I",machine.mem_read(sp+4,24))
            calls.append({"effect":args[1],"packet":bytes(machine.mem_read(args[5],12)).hex()})
            machine.reg_write(UC_X86_REG_ESP,sp+28)
            machine.reg_write(UC_X86_REG_EIP,ret)
    for address in (0x467e00,0x46beb0):
        uc.hook_add(UC_HOOK_CODE,trace,begin=address,end=address)
    uc.reg_write(UC_X86_REG_ESP,stack)
    uc.reg_write(UC_X86_REG_ECX,ctrl)
    try:
        uc.emu_start(0x48b080,end,count=100000)
    except Exception as exc:
        raise ValueError(hex(uc.reg_read(UC_X86_REG_EIP))) from exc
    if uc.reg_read(UC_X86_REG_EIP)!=end:
        raise ValueError("Original effect call did not return")
    final_state,final_count=struct.unpack("<II",uc.mem_read(ctrl+0x2e70c,8))
    return {"calls":calls,"state":final_state,"count":final_count}

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sample",type=Path)
    parser.add_argument("actor",type=int)
    parser.add_argument("target",type=int)
    parser.add_argument("seed",type=int)
    parser.add_argument("draws",type=int)
    args=parser.parse_args()
    print(json.dumps(replay(json.loads(args.sample.read_bytes()),args.actor,args.target,args.seed,args.draws)))
