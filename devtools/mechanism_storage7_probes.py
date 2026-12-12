"""Exercise the 16 original VM handlers for system and scenario storage with synthetic operands."""
from collections import Counter
from hashlib import sha256
from struct import pack
from unicorn import Uc,UC_ARCH_X86,UC_MODE_32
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
    reader = ((0x42c460,0x42c510,0x42c5c0,0x42c670),(0x42ca20,0x42cb10,0x42cc00,0x42ccf0))
    writer = ((0x42c720,0x42c7e0,0x42c8a0,0x42c960),(0x42cde0,0x42ced0,0x42cfc0,0x42d0b0))
    def write(a,*values):
        u.mem_write(a,pack('<'+'I'*len(values),*values))
    def call(pc,*args):
        write(RECORD,0,*args)
        write(STACK,RETURN,0,RECORD,0)
        u.reg_write(UC_X86_REG_ECX,CTRL)
        u.reg_write(UC_X86_REG_ESP,STACK)
        u.emu_start(pc,RETURN,count=2048)
        need(u.reg_read(UC_X86_REG_EIP)==RETURN and u.reg_read(UC_X86_REG_ESP)==STACK+16,hex(pc))
    write(0x7f4488,45)
    counts = Counter()
    for mode in (0,1):
        slots = (10,20,40,320) if mode else (64,128,256,2048)
        base = 0x7f8020+45*0xb0 if mode else 0x7f7c18
        for kind,n in enumerate(slots):
            for i in range(n):
                offset = (kind*(40 if mode else 256))+(i//32*4 if kind==3 else i*(4>>kind))
                p = base+offset
                args = ([0x30000000 if i%3==0 else 0x2000ffff if i%3==1 else 0x2000002d]
                        if mode else [])+[0x20000000+i]
                for v in (0,0xdead80ff):
                    write(p,0xa5a5a5a5)
                    write(CTRL+0x3c,v,0x76543210)
                    call(writer[mode][kind],0,*args)
                    if kind<3:
                        size = 4>>kind
                        expect = pack('<I',v)[:size]+bytes([165])*(4-size)
                        result = int.from_bytes(expect[:size],'little',signed=True)&0xffffffff
                    else:
                        mask = 1<<(31-i%32)
                        expect = pack('<I',0xa5a5a5a5&~mask | (mask if v else 0))
                        result = int(bool(v))
                    need(u.mem_read(p,4)==expect,('write',mode,kind,i,v))
                    call(reader[mode][kind],1,*args)
                    need(u.mem_read(CTRL+0x40,4)==pack('<I',result),('read',mode,kind,i,v))
                    if not mode and kind==3:
                        expect = pack('<I',result)
                    need(u.mem_read(p,4)==expect,('effect',mode,kind,i,v))
                    counts[mode,kind] += 1
    return counts


if __name__=='__main__':
    print(run())
