"""Trace the real delivery route for the six skills sharing dispatch, including those annotated with isolated helpers."""
from hashlib import sha256
from struct import pack,unpack_from
from unicorn import Uc,UC_ARCH_X86,UC_MODE_32,UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_ECX,UC_X86_REG_ESP,UC_X86_REG_EIP

if __package__:
    from .mechanism_probes import ROOT,CTRL,STACK,RECORD,EXPECTED,RETURN,need
else:
    from mechanism_probes import ROOT,CTRL,STACK,RECORD,EXPECTED,RETURN,need


def run():
    image = (ROOT/'analysis/hermit_game.exe').read_bytes()
    need(sha256(image).hexdigest()==EXPECTED,'image')
    u = Uc(UC_ARCH_X86,UC_MODE_32)
    u.mem_map(0x400000,(len(image)+4095)&~4095)
    u.mem_write(0x400000,image)
    u.mem_map(CTRL,0x400000)
    src = CTRL+0x80aec
    target = src+0x520
    sr,tr,event = RECORD,RECORD+0xb0,RECORD+0x400
    def write(a,fmt,*values):
        u.mem_write(a,pack('<'+fmt,*values))
    def field(a,fmt='I'):
        return unpack_from('<'+fmt,u.mem_read(a,4))[0]
    for slot,work,rec in [(0,src,sr),(1,target,tr)]:
        write(work,'HH',1,slot)
        write(work+0x258,'I',rec)
        write(rec+2,'H',slot+1)
        write(rec+15,'B',1)
        write(rec+4,'8B',*([100]*8))
        write(rec+12,'H',1)
        write(rec+0x14,'hh',900,900)
    # Allow a second target on the same test tile.
    other,other_rec = target+0x520,tr+0xb0
    u.mem_write(other,bytes(u.mem_read(target,0x520)))
    write(other+2,'H',2)
    write(other+0x258,'I',other_rec)
    u.mem_write(other_rec,bytes(u.mem_read(tr,0xb0)))
    write(other_rec+2,'H',3)
    write(CTRL+0xdc8ec,'III',2,target,other)
    grid,terrain,mask = CTRL+0x3d68,RECORD+0x24000,RECORD+0x25000
    write(grid+0x8c,'I',terrain+0x100)
    write(grid+0x2659c,'I',terrain)
    write(terrain+4,'HH',1,1)
    for i in range(33):
        write(grid+8+i*4,'I',mask)
    u.mem_write(mask,bytes([1])*8192)
    def monitor(uc,pc,size,data):
        if pc==0x424f80:raise AssertionError('unexpected assert')
        if pc==0x46beb0:
            sp=u.reg_read(UC_X86_REG_ESP)
            emitted.append([field(sp+4),field(sp+8),field(field(sp+24)+10,'h'),field(CTRL+0x2e710)])
            u.reg_write(UC_X86_REG_EIP,field(sp))
            u.reg_write(UC_X86_REG_ESP,sp+4*7)
        trace.append(pc)
    u.hook_add(UC_HOOK_CODE,monitor)
    cases = {29:(3032,10,10),31:(2034,60,20),48:(2035,130,75),55:(3066,0,0),
             57:(3069,0,0),59:(3073,92,23)}
    samples = []
    # Only stub the effect enqueue operation, keeping the iteration and original RNG.
    # Two valid recipients overlap for this dispatch test. No placement is simulated.
    for no,(effect,base,spread) in cases.items():
        for roll in range(128):
            trace,emitted=[],[]
            write(other_rec+0xa4,'B',5 if no==59 else 0)
            write(tr+0xa4,'B',5 if no==59 else 0)
            write(CTRL+0x115aac+5,'B',1)
            write(event,'HBBHBBI',0,0,1,no,0,1,0)
            write(CTRL+0x2e70c,'II',roll<<16,0)
            write(STACK,'IIII',RETURN,0,0,event)
            u.reg_write(UC_X86_REG_ECX,CTRL)
            u.reg_write(UC_X86_REG_ESP,STACK)
            u.emu_start(0x482b50,RETURN,count=200000)
            pc,sp = u.reg_read(UC_X86_REG_EIP),u.reg_read(UC_X86_REG_ESP)
            need(pc==RETURN and len(emitted)==2 and trace.count(0x488bc0)==1 and
                 trace.count(0x48c950)==2 and trace.count(0x482810)==2*(no in (29,31,48)) and
                 trace.count(0x4826f0)==2*(no==59) and not set(trace).intersection({0x484080,0x4843a0,0x485bd0,0x485ed0,0x4864b0}),
                 (no,roll,'dispatch'))
            seed = roll<<16
            draws = 4 if spread else 3
            for j,unit in enumerate((target,other)):
                amount = base+((seed>>16)&32767)%spread if spread else 0
                if no==59:
                    amount = -amount
                need(emitted[j]==[unit,effect,amount,(j+1)*draws],(no,roll,emitted))
                for _ in range(draws):
                    seed = (seed*0x48d159e1+1)&0xffffffff
            need(field(CTRL+0x2e70c)==seed and field(CTRL+0x2e710)==2*draws,(no,roll,'rng'))
            samples.append([no,roll,emitted[0][2],emitted[1][2],2*draws])
    return samples


if __name__=='__main__':
    samples = run()
    print(len(samples),[r for r in samples if r[1]==0])
