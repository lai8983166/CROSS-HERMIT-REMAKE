"""Third inventory, isolated original entry probes. No window, real save, engine or network."""
from collections import Counter
from hashlib import sha256
from pathlib import Path
from struct import pack, unpack
import json

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE, UC_HOOK_MEM_READ
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_ESP, UC_X86_REG_EIP, UC_X86_REG_EAX, UC_X86_REG_EBP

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

    stops = {0x42ca20:100,0x42e240:129,0x42ebc0:137,0x4d0fb0:148,0x4ce090:19}

    def call(start,*args,vm=False):
        write(STACK,'I'*(len(args)+1),RETURN,*args)
        uc.reg_write(UC_X86_REG_ECX,CTRL)
        uc.reg_write(UC_X86_REG_ESP,STACK)
        uc.emu_start(start,RETURN,count=200000)
        pc = uc.reg_read(UC_X86_REG_EIP)
        need(pc==RETURN or (vm and pc in stops), f'incomplete {start:X} at {pc:X}')
        return pc if vm else uc.reg_read(UC_X86_REG_EAX)

    for mode in (0,1,2,255):
        call(0x496390,mode)
        need(uc.mem_read(CTRL+0x117c3c,1)[0]==mode and
             call(0x4963d0)&255==int(mode!=0), ('mode',mode))
    for scene in (79,80,81):
        for flags in (0,0x80000000,0x40000000,0x20000000):
            write(0x7f4488,'H',scene)
            write(0x8093c0,'I',flags)
            need(call(0x436850)==int(scene!=80 or flags==0x40000000),('gate',scene,flags))
    for value in (1,0):
        write(0x7f4488,'H',80)
        call(0x4e29e0,80,3,1,value)
        need(call(0x436850)==value, 'flag roundtrip')
    for scene in (80,82,96,199):
        call(0x4da8e0,scene)
        need(word(0x7f4488)&65535==(96 if scene==199 else scene), ('scene reload',scene))
    for slot in range(128):
        entry = call(0x44c200,slot)
        need(entry==0x5ffcb0+slot*8, ('slot',slot))
        scene = call(0x44c270,slot)&65535
        need(scene==word(entry+2)&65535, ('slot scene',slot))
        call(0x4da860,scene)
        need(call(0x451d10)==(96 if slot==73 else scene), ('reload',slot))

    # Count the signed comparisons actually reached in the otherwise empty export.
    comparisons = []
    def compare(machine,addr,size,unused):
        if size==2 and raw[addr-0x400000]==0x7c:
            comparisons.append(addr)
    hook = uc.hook_add(UC_HOOK_CODE,compare,begin=0x4e3290,end=0x4e3881)
    all_sites = set()
    for total in range(19,81):
        comparisons.clear()
        call(0x4e3290,total//5,total%5)
        need(len(comparisons)==min(60,max(1,total-19)), ('week',total,len(comparisons)))
        all_sites.update(comparisons)
    need(len(all_sites)==60,'week comparisons')
    uc.hook_del(hook)

    # Only synthetic input memory, no device or window calls.
    write(0x7a49fc,'I',RECORD)
    for x,y,box,hit in ((302,15,0x2f,1),(500,15,0x2f,0),(44,735,0x1f,1),(44,500,0x1f,0)):
        write(RECORD+0x196c,'II',x,y)
        write(RECORD+0x198c,'II',1,3)
        write(CTRL,'HH',0,0)
        call(0x4d5c40,RECORD+0x2000,box)
        result = RECORD+0x2000
        need((word(result),word(result+4),word(result+12)&65535)==(hit,hit*3,hit), ('hit',box,x,y))

    # Isolate the two basic blocks after rendering/input. AX is the button code.
    def block(start,end):
        uc.reg_write(UC_X86_REG_EBP,STACK)
        write(STACK-4,'I',CTRL)
        uc.emu_start(start,end,count=100)
        need(uc.reg_read(UC_X86_REG_EIP)==end, ('block',start))
    for button,state in enumerate((2,11,12,7,8,2,2,13)):
        write(CTRL+0x76c6,'H',2)
        uc.reg_write(UC_X86_REG_EAX,button)
        block(0x4a72ab,0x4a731c)
        need(word(CTRL+0x76c6)&65535==state, ('button',button))
    for old in (29,30,31):
        write(CTRL+0x76c6,'HH',8,old)
        write(0x7a4e60,'H',0)
        block(0x4a7891,0x4a78d9)
        need(word(CTRL+0x76c6)==(9 if old==30 else 8+((old+1)<<16)) and
             word(0x7a4e60)&65535==int(old==30), ('fade',old))

    # Fabricated point lists and map, including a blocked first or middle cell.
    point, path, world = RECORD+0x4000, RECORD+0x9000, CTRL+0x100000
    for length in (1,2,3,99,100,101):
        for i in range(length):
            write(point+32*i+2,'HH',i,10+i)
            write(point+32*i+20,'I',point+32*(i+1) if i+1<length else 0)
        write(path+24,'HH',201,202)
        call(0x44f460,point,path,0)
        indices = [0] if length<3 else list(reversed(range(length)))
        pairs = [(i,10+i) for i in indices]
        if length<=100:
            pairs.append((201,202))
        else:
            pairs = pairs[:100]
        need(word(path+32)&65535==len(pairs) and
             uc.mem_read(path+34,2*len(pairs))==bytes(x for pair in pairs for x in pair), ('route',length))
    write(CTRL+0x40,'II',7,3)
    write(CTRL+0xa8,'I',world)
    terrain, costs = RECORD+0xc000,RECORD+0xd000
    write(world+0x2659c,'I',terrain)
    write(world+0x8c,'I',costs)
    write(terrain+4,'HH',7,3)
    write(costs+12,'I',1)
    for blocked in (2,4,7):
        for x in range(7):
            write(terrain+16+6*(7+x),'B',int(x==blocked))
        for fn in (0x44f870,0x44f940):
            uc.mem_write(path,bytes(0x100))
            if fn==0x44f940:
                ok = call(fn,1,1,6,path,0,0)
                end = blocked-1 if blocked>2 else None
            else:
                ok = call(fn,1,1,6,1,path,0,0)
                end = 6 if blocked==7 else None
            need(ok==int(end is not None) and
                 word(path+32)==(1+(end<<16)+(1<<24) if end else 0), ('point',fn,blocked,ok))

    base, count = 0x7a5bca+1000,0x7aa9ea+2
    for length,tail in ((0,9),(3,9),(3,1)):
        write(count,'h',length)
        for i in range(-1,4):
            write(base+10*i,'BBHHHH',10+i,20+i,30+i,40+i,50+i,60+i)
        write(base+10*length+2,'H',tail)
        reads = []
        hook = uc.hook_add(UC_HOOK_MEM_READ,lambda m,t,a,s,v,u: reads.append(a),
                           begin=base,end=base+999)
        call(0x4a28d0,1,123)
        uc.hook_del(hook)
        need(reads==[base+length*10+2]*(1 if tail==1 else length), ('search',reads))
        call(0x4a2700,1,123)
        need(unpack('<h',uc.mem_read(count,2))[0]==length-1, ('count',length,tail))
        got = unpack('<BBHHHHBBHHHH',uc.mem_read(base,20))
        expected = ((11,21,29,41,51,60,12,22,29,42,52,61) if tail==1 else
                    (10,20,30 if length else 9,40,50,60,11,21,31,41,51,61))
        need(got==expected, ('shift',length,tail,got))
    if __package__:
        from .game_mechanisms import DATA, commands, segments
    else:
        from game_mechanisms import DATA, commands, segments
    for va in stops:
        if va!=0x4ce090:
            uc.hook_add(UC_HOOK_CODE,stop,begin=va,end=va)
    vm_source = RECORD+0x30000
    ends = Counter()
    for name in ('T0080','T0082','T0090'):
        binary = (DATA/f'TACTICS/SCRIPT/{name}.BIN').read_bytes()
        uc.mem_write(vm_source,binary)
        for group,index,start,end in segments(binary):
            rows = list(commands(binary,start,end))
            if rows[-1][1]==19:
                continue
            uc.mem_write(CTRL,bytes(0x9500))
            uc.mem_write(0x7f7c18,bytes(0x400))
            write(CTRL+0x92dc,'I',22)
            call(0x4ce730,vm_source+start,0,end-start)
            need(word(CTRL+0x92dc)==22, '7F preserves existing request')
            call(0x4ce460,vm_source+start,0xffffffff,end-start)
            need(word(CTRL+0x10)==vm_source+rows[0][0] and word(CTRL+0x92dc)==0xffffffff,'load')
            call(0x4ce030)
            hook = uc.hook_add(UC_HOOK_CODE,stop,begin=0x4ce090,end=0x4ce090)
            for attempt in range(12):
                offset = word(CTRL+0x1c)
                pc = call(0x4ce8f0,vm=True)
                if attempt==1:
                    need(word(CTRL+0x9250)==0 and word(CTRL+0x9254)==1 and
                         word(CTRL+0x9258)==(0xcccccccc if name=='T0090' else 0), (name,group,index))
                if pc!=RETURN:
                    break
            uc.hook_del(hook)
            if len(rows)==1:
                expected = (0,rows[0][1],4)
            elif name=='T0090':
                expected = ((0x34,129,4) if (group,index)==(0,1) else
                            (0xd8 if (group,index)==(1,1) else 0x3c,19,8))
            else:
                expected = (0x74 if (group,index)==(1,1) else 0x20,100,12)
            actual = (offset,stops[pc],word(CTRL+0x22)>>16)
            need(expected==actual and (offset+rows[0][0],*actual[1:]) in rows,
                 ('dispatch stop',name,group,index,actual))
            ends[stops[pc]] += 1
    need(ends=={100:4,19:5,129:13,137:9,148:9}, ends)
    return dict(image=EXPECTED,vm=ends,retained_request=40,mode=4,gate=14,scene=4,hit=4,button=8,fade=3,ledger=3,route=12,
                search=3,calendar=62,network_slots=128)


if __name__ == '__main__':
    print(json.dumps(run(),sort_keys=True))
