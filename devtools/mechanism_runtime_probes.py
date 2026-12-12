"""Run original dispatchers in Unicorn. No external calls, game launch or save data."""
from collections import Counter
from hashlib import sha256
import argparse
from pathlib import Path
import gzip
import json
from struct import calcsize, pack, unpack, unpack_from

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_BLOCK, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_ESP, UC_X86_REG_EIP

if __package__:
    from .mechanism_probes import ROOT, EXPECTED, STACK, CTRL, RECORD, RETURN, need
else:
    from mechanism_probes import ROOT, EXPECTED, STACK, CTRL, RECORD, RETURN, need


def run(residual):
    image = (ROOT/'analysis/hermit_game.exe').read_bytes()
    need(sha256(image).hexdigest()==EXPECTED,'original identity')
    uc = Uc(UC_ARCH_X86, UC_MODE_32)
    uc.mem_map(0x400000,(len(image)+4095)&~4095)
    uc.mem_write(0x400000,image)
    uc.mem_map(CTRL,0x400000)
    tables = {0x49027b:0x618fb8,0x490afb:0x6190d0,0x4dcf56:0x738998,0x4dfaf8:0x738af8}
    actor,params,result,incoming = RECORD,RECORD+0x2000,RECORD+0x3000,RECORD+0x4000
    log,edges,sequence = [],[],[]
    stops = {0x465140,0x495130}
    def read(a,fmt='I'):
        return unpack('<'+fmt,uc.mem_read(a,calcsize('<'+fmt)))[0]

    def write(a,fmt,*args):
        uc.mem_write(a,pack('<'+fmt,*args))

    def step(machine,pc,size,unused):
        if pc in residual:
            raise ValueError(f'New dispatch to {pc:X}')
        if sequence and sequence[-1] in tables:
            edges.append([sequence[-1],pc])
        sequence.append(pc)
        if pc in stops:
            machine.emu_stop()

    uc.hook_add(UC_HOOK_CODE,step)
    def call(fn,*args):
        sequence.clear()
        edges.clear()
        write(STACK,'I'*(len(args)+1),RETURN,*args)
        uc.reg_write(UC_X86_REG_ECX,CTRL)
        uc.reg_write(UC_X86_REG_ESP,STACK)
        try:
            uc.emu_start(fn,RETURN,count=200000)
        except Exception:
            print(hex(fn),args,[hex(pc) for pc in sequence[-12:]])
            raise
        pc = uc.reg_read(UC_X86_REG_EIP)
        need(pc in stops or pc==RETURN,('incomplete',hex(fn),hex(pc)))
        return pc

    def reset():
        uc.mem_write(actor,bytes(0x5000))
        write(actor,'H',1)
        write(actor+0x258,'I',params)
        write(params+0xf,'B',1)
        write(params+7,'BB',100,85)

    def check(site,index,active,case,observation):
        slot = read(tables[site]+index*4)
        expected = [[site,slot]] if active and slot else []
        need(edges==expected,(hex(site),index,case,edges,expected))
        log.append([f'{site:X}',index,case,f'{slot:X}' if expected else '',observation])

    for index in range(86):
        reset()
        write(params+12,'B',60)
        write(params+0x24,'B',50)
        write(params+0x52,'H',index)
        need(call(0x4db340,params,result)==RETURN,'skill return')
        vec = list(unpack('<16hI',uc.mem_read(result,36)))
        check(0x4dcf56,index,True,'首个技能槽',vec)

    for index in range(1,70):
        reset()
        write(incoming+4,'H',36)
        write(incoming+8,'I',2)
        write(incoming+14,'H',17)
        end = call(0x490180,actor,0,index,incoming)
        check(0x49027b,index,True,'空状态槽',[read(actor+0x14,'B'),read(actor+0x1c),f'{end:X}'])
        for duration in (0,1,2):
            reset()
            write(actor+0x14,'B3xH2xIHH',index,36,duration,0,17)
            need(call(0x490350,actor,0)==RETURN,'tick')
            after = [read(actor+0x14,'B'),read(actor+0x1c),read(actor+0x20,'H')]
            check(0x490afb,index,duration!=1,f'剩余 {duration}',after)
            reset()
            write(actor+0x14,'B3xH2xIHH',index,36,duration,0,17)
            write(params+0x38,'HHH',100,100,100)
            uc.mem_write(params+0x4c,bytes([50]*5))
            need(call(0x4deaa0,actor,result)==RETURN,'numeric')
            check(0x4dfaf8,index,duration!=0,f'剩余 {duration}',list(uc.mem_read(result,13)))
    # Verify the cross-slot and time gates through the parent routines.
    for slot in range(4):
        for duration in (0,1,2):
            reset()
            write(params+0x38,'HHH',100,100,100)
            pos = actor+0x14+16*slot
            write(pos,'B3xH2xIHH',11,36,duration,0,17)
            for phase in ('前','后'):
                if phase=='后':
                    need(call(0x490350,actor,0)==RETURN,'time update')
                    check(0x490afb,11,slot<3 and duration!=1,f'槽{slot} 时长{duration} 周期',
                          [read(pos,'B'),read(pos+8),read(pos+12,'H')])
                need(call(0x4deaa0,actor,result)==RETURN,'base and numeric')
                check(0x4dfaf8,11,slot<3 and duration>(0 if phase=='前' else 1),
                      f'槽{slot} 时长{duration} 周期{phase}',list(unpack('<3H',uc.mem_read(result,6))))
    stops.update([0x493320,0x493180])
    for index in (4,5,9,10,11,13):
        for phase in (178,179):
            reset()
            write(actor+0x14,'B3xH2xIHH',index,36,0,phase,17)
            pc = call(0x490350,actor,0)
            expect = (0x493320 if index in (4,9) else 0x493180 if index in (5,10) else RETURN)
            need(pc==(expect if phase==179 else RETURN),'phase transition')
            check(0x490afb,index,True,f'计数 {phase}',[read(actor+0x20,'H'),f'{pc:X}'])
    # No attack +1A supplies 45. Keep this synthetic branch separate.
    reset()
    need(call(0x48b2e0,45,36,actor,actor,result,result+0x40)==0x465140 and
         read(actor+0x34,'B')==45,'forced slot 2')
    check(0x49027b,45,True,'效果分派到槽2 行36 人为编号',[45,read(actor+0x3c)])
    # Drive each nonzero attack +1A through its caller, with a separate target.
    targets = [(n,read(0x6c2dc8+72*n+26,'B')) for n in range(1,1025)]
    targets = [(n,k) for n,k in targets if k]
    need(len(targets)==74 and len({k for _,k in targets})==20,'attack effects')
    config = [(n,k,7 if k==12 else 1,100) for n,k in targets]
    config.extend((n,k,j,100) for n,k in [(36,11),(37,12)] for j in (0,1,5,7) if j!=(1 if k==11 else 7))
    config.extend([(417,4,1,50),(417,4,1,51),(20,4,1,0)])
    defender,dparams = actor+0x800,params+0x400
    seed = next(i for i in range(10000) if (((i*0x48d159e1+1)>>16)&0x7fff)%100==50)
    for n,k,job,chance in config:
        reset()
        write(defender,'H',1)
        write(defender+0x258,'I',dparams)
        write(dparams+12,'H',job)
        write(dparams+15,'B',1)
        write(params+0xc,'H',1)
        write(params+4,'5B',60,60,60,60,60)
        write(params+0x41,'BH',chance,17)
        write(params+0x48,'I',3600)
        write(CTRL+0x2e70c,'II',seed,0)
        pc = call(0x48b2e0,k,n,actor,defender,result,result+0x40)
        pos = defender+(0x14 if k<40 else 0x34)
        attack = read(0x6b2da0+job*64,'H')
        mode = read(0x6c2dcd+attack*72,'B')
        eligible = k not in (11,12) or (mode in (1,4) if k==11 else mode==2)
        takes = eligible and (n<=100 or chance>50)
        actual = [read(pos,'B'),read(pos+8),read(pos+14,'h'),read(CTRL+0x2e710)]
        draws = (1+int(n>100)) if eligible and k<40 else 0
        need(actual[0]==(k if takes else 0) and actual[3]==draws and
             pc==(0x465140 if takes else 0x495130 if eligible else RETURN),(n,k,actual,pc))
        check(0x49027b,k,takes,f'攻击行{n} 目标职业{job} 类型{mode} 施加值{chance}',actual)
    # Vary inputs to distinguish fixed and data-dependent contributions.
    for index in (5,81,83):
        for stat in (0,1,60,100):
            reset()
            write(params+0xc,'B',stat)
            write(params+0x34,'H',stat)
            write(params+0x3c,'H',stat)
            write(params+0x60,'H',index)
            need(call(0x4db340,params,result)==RETURN,'last skill')
            vec = list(unpack('<16hI',uc.mem_read(result,36)))
            need({5:vec[8],81:vec[16],83:vec[10]}[index]=={5:20+stat,81:18000,83:-32000}[index],index)
            check(0x4dcf56,index,True,f'末槽 属性{stat}',vec)

    if __package__:
        from .mechanism_callbacks import task_rows
    else:
        from mechanism_callbacks import task_rows
    tables[0x421f88] = 0
    dispatch = sorted({(int(r[2],16),int(r[3],16)) for r in task_rows(ROOT,image)})
    for vt,entry in dispatch:
        reset()
        write(actor,'I',vt)
        stops.add(entry)
        need(call(0x421f50,actor)==entry and edges==[[0x421f88,entry]],'task dispatch')
        stops.remove(entry)
        log.append(['421F88',f'{vt:X}','构造表槽0',f'{entry:X}',[]])
    # Inventory selection is independent of how many slots the UI exposes.
    choices = {n:read(0x6d5140+n*56,'B') for n in range(1,360)
               if 0x19 in uc.mem_read(0x6d514d+n*56,3)}
    need(len(choices)==20 and set(choices.values())=={4,5,6,7,9,10,11,12,13,14,15},'gear')
    cases = [(),(0,0,0,0,0,0,0,74)]+[(x,) for x in choices]+[(x,y) for x in choices for y in choices]
    choices[0] = 0
    for items in cases:
        reset()
        write(params,'H',1)
        write(params+6,'H',6)
        for i in range(7):
            write(params+12+8*i,'B',60)
        write(params+0x50,'B',10)
        for i,item in enumerate(items):
            write(params+0x62+2*i,'H',item)
        need(call(0x4b93c0,params,result,incoming)==RETURN,'combat record')
        status = read(result+0x45,'B')
        expected = max([choices[n] for n in items]+[0],key=lambda n:read(0x6f408b+n*16,'B') if n else 0)
        need(status==expected and not edges,('equipment',items,expected,status))
        log.append(['4B93C0','装备',' '.join(map(str,items)) or '无','',[status]])
    for skill in (0,5,81,83):
        for stat in (1,60,135):
            reset()
            write(params,'H',1)
            write(params+6,'H',6)
            for i in range(7):
                write(params+12+8*i,'B',stat)
            write(params+0x50,'B',10)
            write(params+0x52,'H',skill)
            need(call(0x4b93c0,params,result,incoming)==RETURN,'skill projection')
            check(0x4dcf56,skill,True,f'职业6 属性{stat}',[read(result+0x14,'H'),
                  read(result+0x1e,'H'),read(result+0x20)])
    # 4828A0 consumes an RNG step even for guaranteed and rejected effects.
    for kind in (4,5,21):
        for resist_a,resist_c,bonus,length,rng in (
            (0,0,0,183,0), (0,0,0,184,99), (0,50,0,368,50), (0,50,0,368,51),
            (90,0,0,400,30), (100,100,0,600,99), (125,125,0,160,0),
            (100,100,46,400,47), (0,0,20,200,99)):
            reset()
            write(params+10,'BxB',resist_a,resist_c)
            write(params+32,'i',bonus)
            write(incoming+8,'i2xh',length,100)
            write(CTRL+0x2e70c,'II',rng<<16,0)
            need(call(0x4828a0,actor,params,kind,incoming)==RETURN,'resistance')
            rate = min(100,100-(resist_a if kind==5 else resist_c)+bonus)
            ok = rate!=0 and (kind!=21 or rng>rate)
            scale = rate if rate>=0 else 100-rate
            duration = length*scale//100
            actual = [read(incoming+8,'i'),read(incoming+14,'h'),read(CTRL+0x2e710)]
            expected = [duration,-scale,1] if ok and duration>=184 else [0,0,1]
            need(expected==actual and not edges,(kind,expected,actual))
            log.append(['4828A0',kind,f'A={resist_a} C={resist_c} 加值{bonus} 时长{length} 余数{rng}','',actual])
    return log


def additional(image,residual):
    """Count only the three indirect edges per wrapper, never infer its natural caller."""
    uc = Uc(UC_ARCH_X86,UC_MODE_32)
    uc.mem_map(0x400000,(len(image)+4095)&~4095)
    uc.mem_write(0x400000,image)
    uc.mem_map(CTRL,0x400000)
    def slot(a):
        return unpack_from('<I',image,a-0x400000)[0]
    def entered(machine,pc,size,unused):
        if pc in residual:
            raise ValueError(f'New block at {pc:X}')
        if pending:
            path.append([f'{pending.pop():X}',f'{pc:X}'])
    def record(machine,pc,size,unused):
        if pc in current:
            pending.append(pc)
    # Each indirect call terminates a basic block. Observe its instruction
    # and the destination with execution hooks rather than reading outputs.
    out = []
    pending,path = [],[]
    uc.hook_add(UC_HOOK_CODE,record,begin=0x82300d,end=0x832d09)
    uc.hook_add(UC_HOOK_BLOCK,entered)
    first = {slot(0x872c00+4*i) for i in range(20)}
    last = {slot(0x872c50+4*i) for i in range(20)}
    for index in range(256):
        fn = slot(0x86e81c+4*index)
        data = image[fn-0x400000:fn-0x400000+256]
        pc = data.index(bytes.fromhex('ff 14 95 00 2c 87 00'))
        b = data.index(bytes.fromhex('ff 55 f8'))
        c = data.index(bytes.fromhex('ff 14 85 50 2c 87 00'))
        current = {fn+pc,fn+b,fn+c}
        shift = data[81] if data[79:81]==b'\xc1\xe8' else 1 if data[79:81]==b'\xd1\xe8' else 0
        for arg in range(8):
            path.clear()
            uc.mem_write(STACK,pack('<4I',RETURN,arg<<shift,0,0))
            uc.reg_write(UC_X86_REG_ESP,STACK)
            uc.emu_start(fn,RETURN,count=50000)
            need(uc.reg_read(UC_X86_REG_EIP)==RETURN and len(path)==3 and not pending,(index,arg,path,hex(uc.reg_read(UC_X86_REG_EIP))))
            need(int(path[0][1],16) in first and int(path[2][1],16) in last,'paired callbacks')
            out.append([index,arg,*path])
    return out


def replay(known,sites):
    """Re-run the older isolated suites. Separate explicit starts from actual transfers."""
    if __package__:
        from . import mechanism_probes as v2, mechanism_entry_probes as v3, mechanism_activation_probes as v4
    else:
        import mechanism_probes as v2, mechanism_entry_probes as v3, mechanism_activation_probes as v4
    records = []
    for version,module in enumerate((v2,v3,v4),2):
        direct,visited = Counter(),Counter()
        def create(*args,**kwargs):
            machine = Uc(*args,**kwargs)
            start = machine.emu_start
            def begin(pc,*args,**kwargs):
                if pc in known:
                    direct[pc] += 1
                return start(pc,*args,**kwargs)
            machine.emu_start = begin
            def trace(uc,pc,size,ctx):
                if pc in known or pc in sites:
                    visited[pc] += 1
            machine.hook_add(UC_HOOK_CODE,trace)
            return machine
        original = module.Uc
        try:
            module.Uc = create
            module.run()
        finally:
            module.Uc = original
        for address,count in sorted(visited.items()):
            records.append([version,f'{address:X}',direct[address],count])
    return records


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write',type=Path,help='new summary file (default is to verify)')
    args = parser.parse_args()
    image = (ROOT/'analysis/hermit_game.exe').read_bytes()
    reference = json.loads(gzip.decompress((ROOT/'analysis/game-mechanisms-rea-v5.json.gz').read_bytes()))
    need(sha256(image).hexdigest()==EXPECTED==reference['image'],'runtime image')
    functions,sites = [{int(k,16) for k in reference[key]} for key in ('functions','sites')]
    rows = run(functions)
    pairs = additional(image,functions)
    prior = replay(functions,sites)
    need([len({r[k][1] for r in pairs}) for k in range(2,5)]==[20,252,20],'additional targets')
    need(len(rows)==1197 and len(pairs)==2048,'runtime totals')
    print('probe rows',len(rows),Counter(r[0] for r in rows if r[3]),'previous',prior)
    result = dict(image=EXPECTED,probes=rows,additional=pairs,replay=prior)
    if args.write:
        with args.write.open('xb') as stream:
            stream.write(gzip.compress(json.dumps(result,sort_keys=True,separators=(',',':')).encode(),mtime=0))
    else:
        old = ROOT/'analysis/game-mechanisms-runtime-v5.json.gz'
        need(result==json.loads(gzip.decompress(old.read_bytes())),'runtime snapshot mismatch')


if __name__=='__main__':
    main()
