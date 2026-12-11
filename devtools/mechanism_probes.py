"""Bounded original-function probes. No window, real save, engine or network."""
from collections import Counter
from hashlib import sha256
from itertools import product
from pathlib import Path
from struct import pack, unpack
import json

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_ESP, UC_X86_REG_EIP, UC_X86_REG_EAX

ROOT = Path(__file__).resolve().parents[1]
EXPECTED = '588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005'
CTRL, STACK, RETURN, RECORD = 0x2000000, 0x23f0000, 0x23ff000, 0x2200000


def need(cond, label):
    if not cond:
        raise ValueError(label)


def run():
    raw = (ROOT/'analysis/hermit_game.exe').read_bytes()
    need(sha256(raw).hexdigest()==EXPECTED, 'original identity')
    uc = Uc(UC_ARCH_X86, UC_MODE_32)
    uc.mem_map(0x400000, (len(raw)+4095) & ~4095)
    uc.mem_write(0x400000,raw)
    uc.mem_map(CTRL,0x400000)

    def write(addr,fmt,*args):
        uc.mem_write(addr,pack('<'+fmt,*args))

    def word(addr):
        return unpack('<I',uc.mem_read(addr,4))[0]

    def stop(machine,addr,size,unused):
        machine.emu_stop()

    # Observe the selection argument before the external effect. No code patches.
    for va in (0x454ab0,0x4c1f40):
        uc.hook_add(UC_HOOK_CODE,stop,begin=va,end=va)

    def call(start,*args):
        write(STACK,'I'*(len(args)+1),RETURN,*args)
        uc.reg_write(UC_X86_REG_ECX,CTRL)
        uc.reg_write(UC_X86_REG_ESP,STACK)
        uc.emu_start(start,RETURN,count=200000)
        pc = uc.reg_read(UC_X86_REG_EIP)
        need(pc in (RETURN,0x454ab0,0x4c1f40,0x46beb0,0x42c720,0x42e240,0x42ebc0,0x4d0fb0,0x4ce090), f'incomplete {start:X} at {pc:X}')
        return pc,uc.reg_read(UC_X86_REG_ESP)

    # Populate a real 250-slot layout, not substitutions for the ownership tests.
    def unit(n,role,status,side,used=1):
        wk = CTRL+0x80aec+(250-n)*0x520
        rec = RECORD+n*0xb0
        write(wk,'H',used)
        write(wk+0x258,'I',rec)
        write(rec+2,'H',role)
        write(rec+0xf,'B',status)
        write(rec+0xa4,'B',side)
        return wk

    write(0x7f4491,'B',0)
    write(CTRL+0x2ef44,'B',0)
    results = Counter()
    for towers,springs,loss,clock,status in product((3,4),(5,6),(0,1),(0,1),range(6)):
        for n in range(1,11):
            unit(n,401,1,int(not (n<=towers or 5<=n<=4+springs)))
        actor = unit(11,3,status,0)
        write(CTRL+0x2ef34,'B',loss)
        write(CTRL+0x2e6f4,'I',clock)
        pc,esp = call(0x434770)
        actual = word(esp+4) if pc==0x454ab0 else None
        expected = ((8 if springs<6 else 5 if loss else 2) if towers==4 else
                    11 if clock==0 else 14 if status!=1 else None)
        need(actual==expected,(towers,springs,loss,clock,status,actual,expected))
        results[str(actual)] += 1
    for value in (0,1,2,127,128,255):
        write(actor+0x2a7,'B',value)
        pc,_ = call(0x4697f0,actor)
        need(pc==RETURN and uc.reg_read(UC_X86_REG_EAX)==int(value==0),('AI',value))

    # Stop at the register writer. Slot 12 has a deliberately larger value.
    command = RECORD+0x22000
    write(command,'HHI',171,8,0)
    endings = []
    for winner in range(1,12):
        scores = [0]*12
        scores[winner-1] = 100
        scores[11] = 200
        endings.append((scores,winner))
    endings += [([0]*12,1), ([-1]*12,1), ([1,5,5]+[0]*9,2)]
    for scores,target in endings:
        for i,score in enumerate(scores,1):
            write(0x7cf468+i*0x124,'i',score)
        pc,esp = call(0x4d1560,0,command,0)
        need(pc==0x4c1f40 and word(esp+16)==target,('097',scores))

    # Original arithmetic only. Keep target eligibility, timeline, status
    # modifiers and visible HP changes outside this isolated measurement.
    packet = RECORD+0x23000
    record = word(actor+0x258)
    write(record+7,'B',100)
    write(packet,'HH',0,0)
    for fn in (0x48a380,0x48a730):
        pc,_ = call(fn,0x6d4e58+7*29,0x6c2dc8+72*29,actor,packet)
        need(pc==RETURN,fn)
    need(word(packet)==0x000a000a,hex(word(packet)))
    amounts = []
    for roll in range(10):
        write(CTRL+0x2e70c,'II',roll<<16,0)
        pc,_ = call(0x482810,packet,0)
        need(pc==RETURN and word(CTRL+0x2e710)==1 and word(packet+40)==10+roll,('G04',roll))
        amounts.append(word(packet+40))

    # Re-enter via the skill dispatcher with a one-cell map, a center hit,
    # one eligible active subject and no modifiers. Stop before effect enqueue.
    map_ctrl = CTRL+0x3d68
    terrain, mask = RECORD+0x24000, RECORD+0x25000
    write(map_ctrl+0x8c,'I',terrain+0x100)
    write(map_ctrl+0x2659c,'I',terrain)
    write(terrain+4,'HH',1,1)
    write(map_ctrl+8+4,'I',mask)
    write(mask+4,'B',1)
    unit(11,3,1,0)
    write(actor+2,'H',239)
    write(CTRL+0xdc8ec,'II',1,actor)
    uc.hook_add(UC_HOOK_CODE,stop,begin=0x46beb0,end=0x46beb0)
    effects = []
    for roll in range(10):
        write(command,'HBBHBBI',0,239,239,29,0,1,0)
        write(CTRL+0x2e70c,'II',roll<<16,0)
        pc,esp = call(0x482b50,0,0,command)
        need(pc==0x46beb0 and word(esp+4)==actor and word(esp+8)==3032 and
             word(CTRL+0x2e710)==4, ('effect',pc))
        effects.append(word(word(esp+24)+8)>>16)
    need(effects==amounts, effects)

    # Verify first-slot removal thresholds and conflict handling. Stop at
    # the visual effect request after clearing or on normal return.
    cleared = 0
    for stat in (30,31,50,51,75,76,90,91):
        write(record+7,'B',stat)
        for die in (0,34,35,74,75,99):
            write(CTRL+0x2e70c,'II',die<<16,0)
            write(actor+0x14,'IIII',14,7,8,9)
            pc,_ = call(0x492320,actor,actor)
            chance = 35 if stat<=30 else 75 if stat<=50 else 100
            gone = die<chance
            need(pc==(0x46beb0 if gone else RETURN) and
                 bytes(uc.mem_read(actor+0x14,16))==(bytes(16) if gone else pack('<IIII',14,7,8,9)),
                 ('clear',stat,die,hex(pc)))
            cleared += int(gone)
    for old,new in ((14,50),(15,51)):
        write(actor+0x14,'IIII',old,7,8,9)
        pc,_ = call(0x490180,actor,0,new,0)
        need(pc==0x46beb0 and bytes(uc.mem_read(actor+0x14,16))==bytes(16),('conflict',old,new))
    for old,new,ok in ((14,51,0),(14,15,1),(51,14,1)):
        write(actor+0x14,'IIII',old,7,8,9)
        pc,_ = call(0x48fe50,actor,actor+0x14,0,new)
        need(pc==RETURN and uc.reg_read(UC_X86_REG_EAX)==ok, ('priority',old,new))

    # Bring the current VM just to handler dispatch. Never run a reader
    # with missing parameters. Interior END checks are separate forced PCs.
    if __package__:
        from .game_mechanisms import DATA, commands, segments
    else:
        from game_mechanisms import DATA, commands, segments
    handlers = {96:0x42c720,129:0x42e240,137:0x42ebc0,148:0x4d0fb0}
    for target in handlers.values():
        uc.hook_add(UC_HOOK_CODE,stop,begin=target,end=target)
    vm_source = RECORD+0x30000
    first, end_checks = Counter(), 0
    for name in ('T0080','T0082','T0090'):
        binary = (DATA/f'TACTICS/SCRIPT/{name}.BIN').read_bytes()
        uc.mem_write(vm_source,binary)
        for group,index,start,end in segments(binary):
            rows = list(commands(binary,start,end))
            if rows[-1][1]==19:
                continue
            address,opcode,size = rows[0]
            uc.mem_write(CTRL,bytes(0x9500))
            pc,_ = call(0x4ce460,vm_source+start,0xffffffff,end-start)
            need(pc==RETURN and word(CTRL+0x10)==vm_source+address, ('load',name,group,index))
            pc,esp = call(0x4ce8f0)
            need(pc==handlers[opcode] and word(esp+8)==vm_source+address
                 and word(CTRL+0x22)==opcode+(size<<16), ('first',name,group,index,pc))
            first[opcode] += 1
            for pos,op,n in rows:
                if op==19 and n==8:
                    write(CTRL+0x1c,'I',pos-address)
                    hook = uc.hook_add(UC_HOOK_CODE,stop,begin=0x4ce090,end=0x4ce090)
                    pc,_ = call(0x4ce8f0)
                    uc.hook_del(hook)
                    need(pc==0x4ce090 and word(CTRL+0x22)==19+(8<<16), ('end',name,pos))
                    end_checks += 1
    need(sum(first.values())==40 and end_checks==9, 'VM boundaries')
    return {'image':EXPECTED,'434770':dict(results),'4697F0':6,'4D1560':len(endings),
            'skill29_amounts':amounts,'effect3032_amounts':effects,
            'vm_first':dict(first),'vm_end_checks':end_checks,'status14_cleared':cleared,
            'cases':53+sum(first.values())+end_checks+sum(results.values())+6+len(endings)+len(amounts)+len(effects)}


if __name__ == '__main__':
    print(json.dumps(run(),sort_keys=True))
