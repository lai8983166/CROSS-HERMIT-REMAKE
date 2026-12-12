"""Run original event, queue, clamp and skill-5 conversion code against declared inputs."""
from collections import Counter
from hashlib import sha256
from struct import pack,unpack_from
from itertools import product
from unicorn import Uc,UC_ARCH_X86,UC_MODE_32,UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX,UC_X86_REG_ECX,UC_X86_REG_ESP,UC_X86_REG_EIP

if __package__:
    from .mechanism_probes import ROOT,CTRL,STACK,RECORD,EXPECTED,RETURN,need
    from .mechanism_damage7 import gates,decide,deliveries,limit,threshold_cases,combos
else:
    from mechanism_probes import ROOT,CTRL,STACK,RECORD,EXPECTED,RETURN,need
    from mechanism_damage7 import gates,decide,deliveries,limit,threshold_cases,combos


def run():
    image = (ROOT/'analysis/hermit_game.exe').read_bytes()
    need(sha256(image).hexdigest()==EXPECTED,'image')
    u = Uc(UC_ARCH_X86,UC_MODE_32)
    u.mem_map(0x400000,(len(image)+4095)&~4095)
    u.mem_write(0x400000,image)
    u.mem_map(CTRL,0x400000)
    src = CTRL+0x80aec
    target = src+0x520
    sr,tr,event,pool = RECORD,RECORD+0xb0,RECORD+0x200,CTRL+0x2b6f0
    def write(a,fmt,*values):
        u.mem_write(a,pack('<'+fmt,*values))
    def field(a,fmt='I'):
        return unpack_from('<'+fmt,u.mem_read(a,4))[0]
    for work,record in [(src,sr),(target,tr)]:
        write(work,'H',1)
        write(work+0x258,'I',record)
        write(record+15,'B',1)
        write(record+12,'H',1)
    write(event+2,'BB',0,1)
    events = []
    clearing = False
    roll = 0
    def visit(machine,pc,size,data):
        if pc==0x424f80:
            raise ValueError(('assert',hex(field(machine.reg_read(UC_X86_REG_ESP)))))
        if pc in (0x492320,0x4924e0):
            events.append((4,0 if pc==0x492320 else 2))
            if clearing:
                return
        if pc==0x467e00:
            need(clearing,'unplanned RNG')
            machine.reg_write(UC_X86_REG_EAX,roll)
        if pc in (0x493090,0x493180):
            sp = machine.reg_read(UC_X86_REG_ESP)
            need(field(sp+4)==target,'event target')
            events.append((int(pc==0x493180),field(sp+8,'h')))
            return
        if pc==0x48b2e0:
            events.append((3,field(machine.reg_read(UC_X86_REG_ESP)+4,'B')))
        # Omit number rendering, snapshots, secondary effects and status callbacks.
        count = {0x46beb0:6,0x467e00:2,0x495130:2,0x494e70:3,0x4deaa0:0,0x46b3e0:2,0x48b2e0:6,0x492320:3,0x4924e0:3}[pc]
        sp = machine.reg_read(UC_X86_REG_ESP)
        machine.reg_write(UC_X86_REG_ESP,sp+4*(count+1))
        machine.reg_write(UC_X86_REG_EIP,field(sp))
    for a in [0x46beb0,0x467e00,0x495130,0x424f80,0x493090,0x493180,0x494e70,0x4deaa0,0x46b3e0,0x48b2e0,0x492320,0x4924e0]:
        u.hook_add(UC_HOOK_CODE,visit,begin=a,end=a)
    def execute(pc,*args,until=RETURN):
        write(STACK,'I'*(len(args)+1),RETURN,*args)
        u.reg_write(UC_X86_REG_ECX,CTRL)
        u.reg_write(UC_X86_REG_ESP,STACK)
        u.emu_start(pc,until,count=200000)
        need(u.reg_read(UC_X86_REG_EIP)==until,(hex(pc),hex(u.reg_read(UC_X86_REG_EIP))))
    def reset():
        events.clear()
        write(target+0x510,'I',0)
        u.mem_write(pool,bytes(32))

    counts = Counter()
    for h,d,threshold in threshold_cases():
        write(tr+0x14,'hh',180,h)
        write(tr+0x54,'H',threshold)
        execute(0x472550,target,0,d&0xffffffff)
        need(field(tr+0x16,'h')==limit(h,d,threshold,180),(h,d,threshold))
        counts['hp'] += 1
    for threshold,h,a,b in combos():
        reset()
        write(tr+0x14,'hh',180,h)
        write(tr+0x54,'H',threshold)
        for delta in (a,b):
            execute(0x493090,target,delta&65535,0)
        need(field(target+0x510)==pool+8 and field(pool+12)==pool and field(tr+0x16,'h')==h,'head')
        execute(0x493450,target)
        reverse = limit(limit(h,b,threshold,180),a,threshold,180)
        need(field(tr+0x16,'h')==reverse and not field(target+0x510) and not field(pool) and
             not field(pool+8),'clear list')
        counts['reverse'] += 1
        counts['different'] += reverse!=limit(limit(h,a,threshold,180),b,threshold,180)

    # Stop at the first call of the ordinary consumer or common exit.
    for a,b,job,skill,hit in gates():
        reset()
        write(src+0x290,'B',a)
        write(target+0x290,'B',b)
        write(tr+0xc,'H',job)
        write(tr+0xa6,'H',99)
        write(event+4,'hB',skill,hit)
        expected = decide(a,b,job,skill,hit)
        execute(0x4919f0,target,0,event,until=0x491ef0 if expected=='常规' else 0x491ea9)
        need(events==([(0,0)] if expected=='零值' else []) and
             field(tr+0xa6,'H')==(99 if expected=='丢弃' else 0),(a,b,job,skill,hit,expected,events))
        counts['gate'] += 1
    write(src+0x290,'B',1)
    write(target+0x290,'B',1)
    write(tr+0xc,'H',1)
    for no,hit,amount in product(range(1,102),(1,4),(-27,0,19)):
        reset()
        write(event+4,'hB',no,hit)
        write(event+10,'h',amount)
        write(tr+0x14,'hh',180,100)
        write(tr+0x1a,'hh',180,100)
        write(tr+0x54,'H',0)
        execute(0x491ef0,src,target,event)
        expected = deliveries(image,no,hit,amount)
        need(events==expected,(no,hit,amount,events,expected))
        execute(0x493450,target)
        for kind,off in [(0,0x16),(1,0x1c)]:
            need(field(tr+off,'h')==(100+amount if (kind,amount) in expected else 100),
                 (no,hit,amount,off))
        counts['delivery'] += 1
    # Keep 491EF0, both clear functions, and the real 16-byte reset. Supply the random value
    # and omit only the two outgoing effect messages in addition to display callbacks.
    clearing = True
    for no,hit,attr,roll in product((12,29,47),(1,4),(30,31,50,51,75,76,90,91),(0,14,15,34,35,74,75,99)):
        reset()
        write(event+4,'hB',no,hit)
        write(event+10,'h',0)
        write(sr+7,'B',attr)
        slots = bytes([4])*16 + bytes([13])*16 + bytes([45])*16
        u.mem_write(target+0x14,slots)
        execute(0x491ef0,src,target,event)
        index = 0 if no==29 else 2
        rank = sum(attr>=cut for cut in (31,51,76,91))
        chance = image[0x219200+6*rank+image[0x2f408b+16*4]] if no==29 else 100
        expected = bytearray(slots)
        if roll<chance:
            expected[16*index:16*index+16] = bytes(16)
        need(u.mem_read(target+0x14,48)==expected,(no,hit,attr,roll,chance))
        counts['clear'] += 1
    clearing = False

    # Controlled skill selection on the 36 archived character records with jobs.
    archive = (ROOT/'analysis/downloaded_saves/atwiki-all-characters.SAV').read_bytes()
    need(sha256(archive).hexdigest()=='9e9fe2beb7420f494d0e1b8ace86eaf49fc86380f5126bc13e9f7937b19d14eb',
         'archived save')
    for i in range(65):
        off = 0x175c4+i*0x4a0
        record = archive[off:off+0x4a0]
        if not unpack_from('<H',record,6)[0]:
            continue
        base = 0x7e17e8+i*0x4a0
        for pos in range(-1,8):
            u.mem_write(base,record)
            write(base+0x52,'8h',*(5 if j==pos else 0 for j in range(8)))
            execute(0x4b9340,i,0)
            threshold = field(0x7f4518+0x54,'H')
            expected = max(1,min(135,record[12])) if pos>=0 else 0
            need(threshold==expected,(i,pos,threshold,expected))
            u.mem_write(tr,bytes(u.mem_read(0x7f4518,176)))
            h = field(tr+0x16,'h')
            need(h>0,(i,pos,h))
            execute(0x472550,target,0,(-h)&0xffffffff)
            need(field(tr+0x16,'h')==limit(h,-h,expected,h),(i,pos))
            counts['equipped'] += 1
            counts['survived'] += field(tr+0x16,'h')
    need(counts['equipped']==324,'roster')
    return counts


if __name__=='__main__':
    print(run())
