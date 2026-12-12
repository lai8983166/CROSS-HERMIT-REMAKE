"""Original task exit probes in isolated x86, after the last wait. No game process."""
from collections import Counter
from hashlib import sha256
from struct import pack, unpack
import json
import gzip

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

if __package__:
    from .mechanism_probes import ROOT, EXPECTED, STACK, CTRL, RECORD, RETURN, need
else:
    from mechanism_probes import ROOT, EXPECTED, STACK, CTRL, RECORD, RETURN, need


def run():
    image = (ROOT/'analysis/hermit_game.exe').read_bytes()
    need(sha256(image).hexdigest()==EXPECTED,'image')
    report = json.loads(gzip.decompress((ROOT/'analysis/game-mechanisms-rea-v5.json.gz').read_bytes()))
    sites = {int(n,16) for n in report['sites']}
    residual = {int(n,16) for n in report['functions']}
    out = []
    for nxt in (-1, 7, 8, 9, 18, 22, 24, 10):
        result = nxt==10
        uc = Uc(UC_ARCH_X86,UC_MODE_32)
        uc.mem_map(0,0x1000)
        uc.mem_map(0x400000,(len(image)+4095)&~4095)
        uc.mem_write(0x400000,image)
        uc.mem_map(CTRL,0x400000)
        def setword(a,x):
            uc.mem_write(a,pack('<I',x&0xffffffff))
        def word(a):
            return unpack('<I',uc.mem_read(a,4))[0]
        setword(STACK,RETURN)
        setword(0x7a4a00,CTRL)
        setword(0x7a49fc,0)
        setword(RECORD,0x5a0dfc if result else 0x5c306c)
        setword(CTRL+0x30,11 if result else 6)
        uc.mem_write(0x7d7c28,bytes(0x9000))
        setword(0x7e0f04,nxt)
        uc.reg_write(UC_X86_REG_ECX,RECORD)
        uc.reg_write(UC_X86_REG_ESP,STACK)
        path = []
        def step(machine,pc,size,unused):
            path.append(pc)
            if pc in residual:
                raise ValueError(f'new residual {pc:X}')
            # Use the original prologue and resume at the first post-wait instruction.
            if result and pc==0x4bd686:
                machine.reg_write(UC_X86_REG_EIP,0x4bd6b0)
            if not result and pc==0x4d1aa4:
                machine.reg_write(UC_X86_REG_EIP,0x4d1adf)
            # This probe is single-threaded. Do not enter the platform lock APIs.
            if pc in (0x439e99,0x439ec2):
                esp = machine.reg_read(UC_X86_REG_ESP)
                need(word(esp)==CTRL+0x14,'request lock')
                machine.reg_write(UC_X86_REG_ESP,esp+4)
                machine.reg_write(UC_X86_REG_EIP,pc+6)
        uc.hook_add(UC_HOOK_CODE,step)
        try:
            uc.emu_start(0x4bd660 if result else 0x4d1a80,RETURN,count=180000)
        except Exception:
            print(nxt,[hex(x) for x in path[-13:]])
            raise
        need(uc.reg_read(UC_X86_REG_EIP)==RETURN,'incomplete')
        edges = Counter((f'{a:X}',f'{b:X}') for a,b in zip(path,path[1:]) if a in sites and a not in (0x439e99,0x439ec2))
        release = 0x4bd620 if result else 0x4d1a40
        need(path.count(release)==1 and word(RECORD)==0x594a54,'virtual cleanup')
        need(word(CTRL+0x2c)==int(nxt!=-1) and word(CTRL+0x30)==(6 if nxt==-1 else nxt),'request fields')
        need(path.count(0x439e30)==int(nxt!=-1),'request count')
        if nxt!=-1:
            need((path.index(0x439e30)>path.index(release))==result,'ordering')
        need((path.count(0x56de9b)==(0 if result else 205)) and
             len(edges)==(1 if result else 8),'cleanup callbacks')
        out.append([nxt,word(CTRL+0x2c),word(CTRL+0x30),word(RECORD),len(path),
                    [[a,b,c] for (a,b),c in sorted(edges.items())]])
    return out



def routes():
    """Run decision branches. Leave asset loads, rewards, advancement and waits to their own tests."""
    image = (ROOT/'analysis/hermit_game.exe').read_bytes()
    need(sha256(image).hexdigest()==EXPECTED,'image')
    results = []
    cases = [(0,0,0),(0,1,0),(1,1,0),(1,2,0),(2,1,0)]
    cases += [(flag,alternative,month) for flag in (0,1) for alternative in (0,1) for month in (4,15)]
    for x,y,month in cases:
        uc = Uc(UC_ARCH_X86,UC_MODE_32)
        uc.mem_map(0,4096)
        uc.mem_map(0x400000,(len(image)+4095)&~4095)
        uc.mem_write(0x400000,image)
        uc.mem_map(CTRL,0x400000)
        def setval(a,fmt,*values):
            uc.mem_write(a,pack('<'+fmt,*values))
        def word(a):
            return unpack('<I',uc.mem_read(a,4))[0]
        setval(STACK,'I',RETURN)
        setval(0x7a4a00,'I',CTRL)
        setval(0x7a49fc,'I',0)
        uc.mem_write(0x7d7c28,bytes(0x9000))
        setval(0x7a528e,'hh',month,4)
        setval(0x7a5296,'hh',x,y)
        setval(0x7a52f8+x*112,'h',0)
        setval(0x7f4491,'B',x)
        setval(0x7f4505,'B',y)
        setval(0x7e1180,'h',1)
        setval(0x7e11a8,'h',0)
        setval(0x7cf46c+0x124,'h',3)
        setval(CTRL+0x30,'I',12 if month else 10)
        uc.reg_write(UC_X86_REG_ECX,RECORD)
        uc.reg_write(UC_X86_REG_ESP,STACK)
        skip = {0x4b9052:4,0x4c1b17:0,0x4c1b48:0,0x4c1b54:0,0x4c1bf8:0,0x4c1c58:0,
                0x4c1b68:4,0x4c1bcf:4,0x4c1c0c:4,0x4c1c8c:8,0x4c1ce2:8,
                0x439e99:4,0x439ec2:4}
        seen = []
        args = []
        def step(machine,pc,size,unused):
            if pc==0x422360:
                machine.emu_stop()
            if pc in skip:
                esp = machine.reg_read(UC_X86_REG_ESP)
                seen.append(f'{pc:X}')
                if pc in (0x4c1c8c,0x4c1ce2):
                    need(word(esp)==0x5a0f7c,'CH003')
                    args.append(word(esp+4))
                machine.reg_write(UC_X86_REG_ESP,esp+skip[pc])
                machine.reg_write(UC_X86_REG_EIP,pc+size)
        uc.hook_add(UC_HOOK_CODE,step)
        uc.emu_start(0x4c1aa0 if month else 0x4b8ff0,RETURN,count=100000)
        requested = word(CTRL+0x30)
        need(word(CTRL+0x2c)==1 and uc.reg_read(UC_X86_REG_EIP)==(RETURN if month else 0x422360),'routing')
        if month:
            actual = [word(RECORD+48)&65535,word(0x7cf46c+0x124)&65535,word(0x7e11a8)&65535]
            need(actual==([1,3,3 if y else 0] if x else [2 if month==15 else 0,4,0]),actual)
            need(requested==((13 if y else 15) if x else 6) and args==([] if x else [18 if month==15 else 7]),'CH003 branch')
        else:
            actual = [word(0x7a5296)&65535]
            need(actual==[x+(x!=y)] and requested==(12 if x==y else 16),'class counter')
        results.append([month,x,y,requested,args,actual,seen])
    return results


def snapshot():
    if __package__:
        from .mechanism_sources_probes import run as check_sources
    else:
        from mechanism_sources_probes import run as check_sources
    return dict(image=EXPECTED,exits=run(),routes=routes(),sources=check_sources())


if __name__=='__main__':
    import argparse
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--write',action='store_true')
    args = cli.parse_args()
    record = snapshot()
    path = ROOT/'analysis/game-mechanisms-tests-v6.json.gz'
    if args.write:
        with path.open('xb') as stream:
            stream.write(gzip.compress(json.dumps(record,sort_keys=True,separators=(',',':')).encode(),mtime=0))
    need(record==json.loads(gzip.decompress(path.read_bytes())),'snapshot mismatch')
    print('exits',len(record['exits']),'routes',len(record['routes']),record['sources']['templates'])
