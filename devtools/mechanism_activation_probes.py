"""Isolated original instructions only. No save imports, sockets or GUI."""
from collections import Counter
from hashlib import sha256
import json
from struct import pack, unpack, unpack_from

from unicorn import UC_HOOK_CODE, Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_ESP, UC_X86_REG_EIP, UC_X86_REG_EAX

if __package__:
    from .mechanism_probes import ROOT, EXPECTED, STACK, CTRL, RECORD, RETURN, need
else:
    from mechanism_probes import ROOT, EXPECTED, STACK, CTRL, RECORD, RETURN, need


def run():
    raw = (ROOT/'analysis/hermit_game.exe').read_bytes()
    need(sha256(raw).hexdigest()==EXPECTED,'original image')
    uc = Uc(UC_ARCH_X86, UC_MODE_32)
    uc.mem_map(0x400000,(len(raw)+4095)&~4095)
    uc.mem_write(0x400000,raw)
    uc.mem_map(CTRL,0x400000)

    def write(a,fmt,*values):
        uc.mem_write(a,pack('<'+fmt,*values))

    def val(a):
        return unpack('<H',uc.mem_read(a,2))[0]

    vm_stops = {0x42ca20:100,0x42e240:129,0x4ce090:19,0x4c61c0:30,0x4d0fb0:148}

    def call(fn,*args,vm=False):
        write(STACK,'I'*(1+len(args)),RETURN,*args)
        uc.reg_write(UC_X86_REG_ECX,CTRL)
        uc.reg_write(UC_X86_REG_ESP,STACK)
        uc.emu_start(fn,RETURN,count=200000)
        pc = uc.reg_read(UC_X86_REG_EIP)
        if vm:
            need(pc==RETURN or pc in vm_stops,('VM timeout',hex(pc)))
            return pc
        need(pc==RETURN, ('incomplete',hex(fn)))
        return uc.reg_read(UC_X86_REG_EAX)

    # Loading by record index and choosing a script by the reloaded number
    # are separate operations. Never dispatch the selected scripts here.
    hits = Counter()
    for s in range(400):
        call(0x4da860,s)
        scene = call(0x451d10)
        need(scene==val(0x6ad1d0+42*s) and val(0x7f448a)==val(0x6ad1d2+42*s),'scene reload')
        at, = unpack_from('<I',raw,0x20bc78+scene*4)
        label = raw[at-0x400000:at-0x400000+9].lower()
        if label in (b't0080.bin',b't0082.bin',b't0090.bin'):
            hits[label.decode()] += 1

    need(hits=={'t0080.bin':3,'t0082.bin':6,'t0090.bin':29},'loaded labels')
    call(0x4e1ca0)
    need(uc.mem_read(0x7d4f3c,128)==bytes([1]*11+[0]*117),'default flags')
    call(0x44bd70)
    initial = bytes(uc.mem_read(0x7a2988,256))
    need(initial==raw[0x2000b0:0x2001b0],'selection copy')
    call(0x44be10)
    need(uc.mem_read(0x7a2988,256)==initial,'initial merge')
    # Synthetic alternate flag. It does not demonstrate how a user would set it.
    call(0x4e3170,73)
    call(0x44be10)
    expected = bytearray(initial)
    expected[146] = 1
    need(uc.mem_read(0x7a2988,256)==expected,'73 not included in merge')
    need(call(0x44c270,73)==199,'slot 73')
    call(0x4da860,199)
    need(call(0x451d10)==96,'slot 73 reload')

    # Empty both inputs before testing each individual selection bit.
    for slot in range(128):
        uc.mem_write(0x7d4f3c,bytes(128))
        uc.mem_write(0x7a2988,bytes(256))
        call(0x4e3170,slot)
        call(0x44be10)
        need(int.from_bytes(uc.mem_read(0x7a2988,256),'little')==1<<(16*slot),('merge',slot))

    # Start at the real objective router with an empty unit list. Stop before
    # assertions / object-dependent operations. Check scene 80's second gate.
    write(CTRL+0x117c38,'I',RECORD+0x49000)
    def route_to(stop):
        write(STACK,'I',RETURN)
        uc.reg_write(UC_X86_REG_ECX,CTRL)
        uc.reg_write(UC_X86_REG_ESP,STACK)
        uc.emu_start(0x432100,stop,count=200000)
        need(uc.reg_read(UC_X86_REG_EIP)==stop,('objective router',hex(stop)))
    for i in (81,90,91,92,93,94,95,96,97,99,82,83):
        call(0x4da860,i)
        route_to(0x4327e0 if i in (82,83) else 0x43243c)
    call(0x4da860,80)
    call(0x4e29e0,80,3,0,1)
    for bit in (0,1):
        call(0x4e29e0,80,3,1,bit)
        route_to(0x4365fa)
        need(uc.reg_read(UC_X86_REG_EAX)==bit and call(0x436850)==bit,'shared gate')

    # Feed both original implementations identical 7x7 terrain, occupancy and packets.
    world,terrain,cost,occ,grid = RECORD,RECORD+0x40000,RECORD+0x41000,RECORD+0x42000,RECORD+0x43000
    packet = RECORD+0x44000
    for gap in (0,8):
        write(CTRL+0x40+gap,'II',7,7)
        write(CTRL+0xa8+gap,'I',world)
    write(world+0x2659c,'II',terrain,occ)
    write(occ,'I',grid)
    write(world+0x8c,'I',cost)
    write(terrain+4,'HH',7,7)
    write(cost+12,'I',1)
    comparisons = Counter()
    for direction in (1,2,3,4,6,7,8,9):
        dx,dy = unpack_from('<hh',raw,0x1ff95c+direction*4)
        for blocked in (0,1,2,3):
            for occupied in (False,True):
                for avoid in (0,1):
                    uc.mem_write(terrain+16,bytes(49*6))
                    uc.mem_write(grid,bytes(49*2))
                    if blocked:
                        cell = (3+dy*blocked)*7+3+dx*blocked
                        write(grid+2*cell+1 if occupied else terrain+16+6*cell,'B',1)
                    for kind,pair in [('direct',(0x44f870,0x438ad0)),('ray',(0x44f940,0x438ba0))]:
                        results = []
                        for fn in pair:
                            uc.mem_write(packet,bytes([0x5a])*236)
                            goal = (3+3*dx,3+3*dy) if kind=='direct' else (direction,)
                            ok = call(fn,3,3,*goal,packet,0,avoid)
                            results.append((ok,bytes(uc.mem_read(packet,236))))
                        steps = blocked-1 if blocked and (not occupied or avoid) else 3
                        if kind=='direct' and steps<3:
                            steps = 0
                        need(results[0]==results[1] and results[0][0]==int(steps>0),
                             ('route',kind,direction,blocked,occupied,avoid))
                        if steps:
                            need((val(packet+24),val(packet+26))==(3+steps*dx,3+steps*dy),'end cell')
                        comparisons[kind] += 1
    # From the original AI dispatch through the ray call. Stop at its return PC.
    unit,props,search = RECORD+0x46000,RECORD+0x47000,CTRL+0x2a634
    write(search+0x48,'II',7,7)
    write(search+0xb0,'I',world)
    uc.mem_write(terrain+16,bytes(49*6))
    uc.mem_write(grid,bytes(49*2))
    write(unit,'H',1)
    write(unit+0x258,'I',props)
    write(unit+0x28a,'B',1)
    write(unit+0x290,'B',23)
    write(unit+0x2ec,'II',96<<16,48<<16)
    traced = []
    def hit(uc,pc,size,user):
        traced.append(pc)
    hooks = [uc.hook_add(UC_HOOK_CODE,hit,begin=a,end=a) for a in (0x4771d0,0x438ba0,0x44f940)]
    uc.ctl_flush_tb()  # The two ray targets were translated before installing entry hooks.
    for mode in (0,1):
        for seed in range(3):
            traced.clear()
            write(unit+0x2a7,'B',mode)
            write(CTRL+0x2e70c,'I',seed<<16)
            write(STACK,'II',RETURN,unit)
            uc.reg_write(UC_X86_REG_ECX,CTRL)
            uc.reg_write(UC_X86_REG_ESP,STACK)
            uc.emu_start(0x475700,0x477342,count=200000)
            need(uc.reg_read(UC_X86_REG_EIP)==0x477342 and traced==[0x4771d0,0x438ba0] and
                 uc.reg_read(UC_X86_REG_EAX)==1,('patrol trace',traced))
            direction = raw[0x218cc9+seed*12]
            dx,dy = unpack_from('<hh',raw,0x1ff95c+direction*4)
            need((val(unit+0x30c),val(unit+0x30e))==(3+3*dx,3+3*dy),'patrol end cell')
    for h in hooks:
        uc.hook_del(h)

    # Compare chain lengths 1 and 2 before any map query would be required.
    for length in (1,2):
        for fn,count in ((0x44f460,2),(0x438610,length-1)):
            write(grid+20,'I',grid+32 if length==2 else 0)
            write(grid+52,'I',0)
            call(fn,grid,packet,0)
            need(val(packet+32)==count,('chain',length,hex(fn)))
    # Course list: force the count to disagree with two enabled rows.
    group = 0x7a5bca+1000
    uc.mem_write(group,bytes(1000))
    write(0x7aa9ec,'H',0)
    call(0x4a24a0,1,1)
    need(val(0x7aa9ec)==1 and val(group+2)==1,'course insert')
    write(0x7aaa12,'H',102)
    write(0x7aa9ec,'H',0)
    for active,blocked,count in [(1,0,2),(1,1,1),(0,0,1)]:
        write(group+990,'BBH',active,blocked,2)
        call(0x4a8b50,0)
        need(val(0x7d6a14)==count and val(0x7d630e)==1 and
             (count==1 or val(0x7d6314)==2),'course scan')
    # Force only the first comparison result, after the original comparison
    # returns. Do not force the VM PC, step past truncated input or edit the file.
    if __package__:
        from .game_mechanisms import DATA, commands, segments
    else:
        from game_mechanisms import DATA, commands, segments
    def choose(machine,pc,size,user):
        forced.append(pc)
        machine.reg_write(UC_X86_REG_EAX,branch)

    def halt(machine,pc,size,user):
        machine.emu_stop()

    source = RECORD+0x60000
    ends = Counter()
    for name in ('T0080','T0082','T0090'):
        data = (DATA/f'TACTICS/SCRIPT/{name}.BIN').read_bytes()
        uc.mem_write(source,data)
        for g,i,start,end in segments(data):
            ops = list(commands(data,start,end))
            if len(ops)==1 or ops[-1][1]==19:
                continue
            for branch in (0,1):
                forced = []
                uc.mem_write(CTRL,bytes(0x9500))
                uc.mem_write(0x7f7c18,bytes(0x400))
                call(0x4ce460,source+start,0xffffffff,end-start)
                call(0x4ce030)
                hooks = [uc.hook_add(UC_HOOK_CODE,halt,begin=va,end=va) for va in vm_stops]
                hooks.append(uc.hook_add(UC_HOOK_CODE,choose,begin=0x4c2495,end=0x4c2495))
                uc.ctl_flush_tb()
                for attempt in range(12):
                    offset = unpack('<I',uc.mem_read(CTRL+0x1c,4))[0]
                    pc = call(0x4ce8f0,vm=True)
                    if pc!=RETURN:
                        break
                for h in hooks:
                    uc.hook_del(h)
                expect = ((0x74 if (g,i)==(1,1) else 0x20,100,12) if not branch else
                          (0x34,129,4) if (g,i)==(0,1) else (0xd8 if (g,i)==(1,1) else 0x3c,19,8))
                need(len(forced)==1 and (offset,vm_stops.get(pc),val(CTRL+0x24))==expect,
                     ('conditional',name,g,i,branch,forced,offset,hex(pc)))
                ends[vm_stops[pc]] += 1
    need(ends=={100:10,129:1,19:9},ends)
    return dict(conditional_stops=ends,single_flags=128,objective_dispatch=14,patrol_dispatch=6,course_scan=3,scene_records=400,selected=hits,slot73=[0,1,199,96],path_pairs=comparisons,chain_pairs=2)


if __name__=='__main__':
    print(json.dumps(run(),sort_keys=True))
