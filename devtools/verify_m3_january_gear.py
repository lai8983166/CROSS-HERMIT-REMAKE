"""Compare January inventory writes and live battle stats to the original x86."""
import argparse
import hashlib
import json
import struct
from pathlib import Path

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_EBP, UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

from tools.tactics_exit_emulation import SOURCE, SOURCE_SHA256


def verify(before,after,commands,projected):
    image=SOURCE.read_bytes()
    assert hashlib.sha256(image).hexdigest()==SOURCE_SHA256
    cpu=Uc(UC_ARCH_X86,UC_MODE_32)
    cpu.mem_map(0x400000,0x1000000)
    cpu.mem_write(0x400000,image)
    cpu.mem_map(0x10000,0x30000)
    stop,ui,dest,modifier,frame,stack=0x11000,0x12000,0x16000,0x18000,0x31000,0x37000

    def write(at,fmt,*values):cpu.mem_write(at,struct.pack('<'+fmt,*values))
    def read(at,fmt):return struct.unpack('<'+fmt,cpu.mem_read(at,struct.calcsize('<'+fmt)))
    def run(start,end):
        cpu.emu_start(start,end,count=250000)
        assert cpu.reg_read(UC_X86_REG_EIP)==end
    def call(entry,*args):
        write(stack,'I'*(1+len(args)),stop,*args)
        cpu.reg_write(UC_X86_REG_ESP,stack)
        cpu.reg_write(UC_X86_REG_ECX,ui)
        run(entry,stop)
        return cpu.reg_read(UC_X86_REG_EAX)

    write(0x7aacac,'360H',*before['item_flags'])
    def refresh(character):
        for item in range(1,361):call(0x4b5af0,character,item)
    for actor in before['participants']:
        ptr=0x7e17e8+actor['character_id']*0x4a0
        write(ptr+2,'H',actor['character_id'])
        write(ptr+6,'H',actor['job'])
        write(ptr+0x50,'B',actor['level_50'])
        write(ptr+0x52,'8H',*actor['equipped_skills'])
        write(ptr+0x62,'8H',*actor['equipped_items'])
        for index,value in enumerate(actor['attributes']):write(ptr+12+index*8,'B',value)
    used=0
    for cmd in commands:
        if cmd['op']!='return_gear':continue
        member,item,slot=cmd['member_id'],cmd['item'],cmd['slot']
        ptr=0x7e17e8+0x4a0*member
        job,=read(ptr+6,'H')
        slots=image[0x2b2d88+64*job+4]
        refresh(ptr)
        assert 0<=slot<slots and ((read(0x7aacaa+2*item,'H')[0]>>8)&15)==1
        write(ui+0x570,'B',slots)
        assert call(0x4b1110,ptr,slot,item)&0xffff==1
        # The personal screen marks both possession state and owner, then writes
        # the selected slot and releases any item formerly held in that slot.
        write(ui+0x596,'H',member)
        write(0x7d6a34,'H',0)
        write(0x7d6a56,'H',item)
        cpu.reg_write(UC_X86_REG_EBP,frame)
        write(frame-4,'I',ui)
        write(frame-0x28,'I',item-1)
        run(0x4b085f,0x4b08ca)
        write(frame-0x1c,'I',slot)
        write(frame-0x38,'I',ptr)
        run(0x4b01df,0x4b025a)
        refresh(ptr)
        used+=1
    assert list(read(0x7aacac,'360H'))==after['item_flags']
    layout={'hp':(0x14,'H'),'hp_recovery':(0x18,'H'),'speed':(0x2e,'H'),
            'attack_rate':(0x2c,'B'),'armor':(0x4d,'B'),'body':(0x4e,'B'),
            'magic_body':(0x4f,'B'),'magic_resist':(0x50,'B'),'mental':(0x52,'H')}
    if projected and all('evasion' in row for row in projected.values()):
        layout['evasion']=(0x4c,'B')
    if projected and all('spread' in row for row in projected.values()):
        layout.update({'range':(55,'B'),'accuracy':(56,'H'),'power':(58,'H'),'spread':(60,'H')})
    for key,expected in projected.items():
        ptr=0x7e17e8+int(key)*0x4a0
        assert list(read(ptr+0x62,'8H'))==expected['items']
        cpu.mem_write(dest,bytes(176))
        call(0x4b93c0,ptr,dest,modifier)
        original={name:read(dest+offset,fmt)[0] for name,(offset,fmt) in layout.items()}
        assert original=={name:expected[name] for name in layout},(key,original,expected)
    print(f'Original x86 matched {used} equips, 360 inventory flags and {len(projected)} battle records across {len(layout)} affected fields each')


if __name__=='__main__':
    cli=argparse.ArgumentParser()
    for name in ('before','after','commands','projected'):cli.add_argument(name,type=Path)
    args=cli.parse_args()
    verify(*(json.loads(p.read_bytes()) for p in (args.before,args.after,args.commands,args.projected)))
