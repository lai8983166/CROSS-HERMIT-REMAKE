"""Original application initializer and exit callbacks with an isolated atexit list."""
from collections import Counter
from struct import pack, unpack
from hashlib import sha256
import json
import gzip
from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX,UC_X86_REG_EIP,UC_X86_REG_ESP,UC_X86_REG_EBP
if __package__:
    from .mechanism_probes import CTRL, STACK, RECORD, EXPECTED, ROOT, RETURN, need
else:
    from mechanism_probes import CTRL, STACK, RECORD, EXPECTED, ROOT, RETURN, need


def run():
    image = (ROOT/'analysis/hermit_game.exe').read_bytes()
    need(sha256(image).hexdigest()==EXPECTED,'image')
    u = Uc(UC_ARCH_X86,UC_MODE_32)
    u.mem_map(0,4096)
    u.mem_map(0x400000,(len(image)+4095)&~4095)
    u.mem_write(0x400000,image)
    u.mem_map(CTRL,0x400000)
    report = json.loads(gzip.decompress((ROOT/'analysis/game-mechanisms-rea-v5.json.gz').read_bytes()))
    sites = {int(n,16) for n in report['sites']}
    trace,handlers = [],[]
    def write(addr,*values):
        u.mem_write(addr,pack('<'+'I'*len(values),*values))
    def hook(uc,pc,sz,context):
        trace.append(pc)
        if pc==0x571350:
            sp = uc.reg_read(UC_X86_REG_ESP)
            ret,handler = unpack('<II',uc.mem_read(sp,8))
            handlers.append(handler)
            uc.reg_write(UC_X86_REG_EAX,0)
            uc.reg_write(UC_X86_REG_ESP,sp+4)
            uc.reg_write(UC_X86_REG_EIP,ret)
        if pc==0x424f80:
            raise RuntimeError('unexpected assertion')
    u.hook_add(UC_HOOK_CODE,hook)
    def execute(entry,stop):
        u.reg_write(UC_X86_REG_ESP,STACK-(4 if entry==0x56e396 else 0))
        u.reg_write(UC_X86_REG_EBP,STACK)
        write(STACK,0,RETURN,0,0,1)
        try:
            u.emu_start(entry,stop,count=400000)
        except Exception:
            print('last', [hex(pc) for pc in trace[-10:]])
            raise
        need(u.reg_read(UC_X86_REG_EIP)==stop,'incomplete')
    # Empty engine and application objects. The cleanup tests these pointers.
    write(0x7a49fc,CTRL,CTRL+1024*1024)
    execute(0x56e2c4,RETURN)
    need(handlers==[0x4da0e0,0x4da1e0,0x4da2e0],'atexit calls')
    write(RECORD,*handlers)
    write(0x80bb84,RECORD+12,RECORD)
    execute(0x56e396,0x56e3d1)
    edges = Counter((f'{a:X}',f'{b:X}') for a,b in zip(trace,trace[1:]) if a in sites)
    if __package__:
        from .mechanism_sweep import INIT
    else:
        from mechanism_sweep import INIT
    observed = [[a,b,c] for (a,b),c in edges.items()]
    need(observed==INIT and len(trace)==159052,'callback trace')
    return [len(trace),len(observed)]


if __name__=='__main__':
    print(run())
