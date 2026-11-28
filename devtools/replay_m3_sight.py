"""Run original 47E460 on a guest sight capture for an actor and destination."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import struct
import zlib

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_ECX, UC_X86_REG_ESP, UC_X86_REG_EIP


def replay(sample, actor, cell):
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
    stack, end = 0x70008000, 0x70010000
    put(stack-32768,bytes(32768))
    put(stack,struct.pack("<4I",end,ctrl+0x80aec+actor*0x520,*cell))
    checks = []
    def trace(machine, address, size, unused):
        if address==0x43c1d0:
            sp = machine.reg_read(UC_X86_REG_ESP)
            checks.append(list(struct.unpack("<5i",machine.mem_read(sp+4,20))))
    uc.hook_add(UC_HOOK_CODE,trace,begin=0x43c1d0,end=0x43c1d0)
    uc.reg_write(UC_X86_REG_ESP,stack)
    uc.reg_write(UC_X86_REG_ECX,ctrl)
    uc.emu_start(0x47e460,end,count=200000)
    if uc.reg_read(UC_X86_REG_EIP)!=end:
        raise ValueError("Original sight call did not return")
    return {"visible":uc.reg_read(UC_X86_REG_EAX),"checks":checks,
            "image_sha256":digest}


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sample",type=Path)
    parser.add_argument("actor_slot",type=int,choices=range(250),metavar="SLOT")
    parser.add_argument("cell",type=int,nargs=2)
    args=parser.parse_args()
    print(json.dumps(replay(json.loads(args.sample.read_bytes()),args.actor_slot,args.cell)))
