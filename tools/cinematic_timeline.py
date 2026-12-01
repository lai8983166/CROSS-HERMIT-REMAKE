"""Export original cinematic draw submissions at scheduler yields, without copying textures."""
import argparse
import gzip
import hashlib
import json
import struct
from pathlib import Path

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

ROOT = Path(__file__).resolve().parents[1]
IMAGE = ROOT / "analysis/pid34888_main.exe"
IMAGE_SHA = "cae31e8db98f88833baf0f91c369c6396379407ef2f6c7f1d86bd25d26d8cb7f"
DRAW = {0x410310:7,0x504f10:4,0x505000:8,0x505260:8,0x505580:12,
        0x505a60:10,0x505b90:14,0x505460:8,0x505cc0:8,0x4079c0:2}
TASK, STACK, STOP = 0x1000000, 0x2000000, 0x3000000
MODES = {"ending":(0x4fb430,0x4fc099,0x5d00,33,9),
         "opening":(0x5063a0,0x50a030,0x3f4c,31,1),
         "demo":(0x4e3ae0,0x4e6c53,0x459e,31,None)}


def export(mode, report=None):
    entry,yield_return,total,track,successor = MODES[mode]
    image = IMAGE.read_bytes()
    if hashlib.sha256(image).hexdigest() != IMAGE_SHA:
        raise ValueError("unexpected original executable")
    cpu = Uc(UC_ARCH_X86, UC_MODE_32)
    cpu.mem_map(0x400000, (len(image) + 4095) & ~4095)
    cpu.mem_write(0x400000, image)
    for address in (TASK, STACK, STOP):
        cpu.mem_map(address, 0x10000)
    resource = 0x4000000
    device = 0x4100000
    cpu.mem_map(device,0x10000)
    cpu.mem_write(0x7a49fc,struct.pack("<I",device))
    cpu.mem_write(0x7a4a00,struct.pack("<I",device))
    texture_id = 0
    if mode != "ending":
        extra = (ROOT/"CROSS HERMIT/CROSS HERMIT/DATA/OP/OPDATA2.BIN").read_bytes()
        blocks = struct.unpack_from("<7I",extra,8)
        cpu.mem_map(resource,(len(extra)+4095)&~4095)
        cpu.mem_write(resource,extra)
        # 409B70 binds the animation program and descriptor tables into the task.
        cpu.mem_write(TASK+0x260,struct.pack("<6I",resource,*[resource+v for v in blocks[:5]]))
        cpu.mem_write(TASK+0x288,struct.pack("<I",11))
        cpu.mem_write(0x765728,bytes(0x58*256))
    # Asset registration, flip, clock, audio and return-to-school are host boundaries.
    # Keep all original time counters, sprite selection, movement, fades and credit scroll.
    for address, pop in {0x4fc1d0:0,0x415420:0,0x416a10:4,0x41e500:0,0x41f4e0:4,
                         0x464d30:0,0x56ce80:0,0x4db060:0,0x422360:4,0x439e30:4,0x4501d0:4,0x41e190:8,
                         0x415480:8,0x416370:20,0x50af40:0,0x4e77b0:0,0x4db230:0,
                         0x4077c0:4,0x407870:8,0x41ed00:4,
                         **{a:n*4 for a,n in DRAW.items()}}.items():
        cpu.mem_write(address, b"\xc2" + struct.pack("<H", pop))
    cpu.mem_write(0x41e3d0, bytes.fromhex("b801000000c3"))
    cpu.mem_write(0x4db270, bytes.fromhex("b801000000c3"))
    frames, commands, lookup, shapes = [], [], {}, []
    music = []
    returned = []
    voices = []
    phases = []

    def observer(uc, address, size, context):
        nonlocal texture_id
        sp = uc.reg_read(UC_X86_REG_ESP)
        if address in DRAW:
            count = DRAW[address]
            args = struct.unpack("<"+"I"*count, uc.mem_read(sp+4, count*4))
            if address == 0x4079c0:
                sprite = uc.reg_read(UC_X86_REG_ECX)
                depth = struct.unpack("<H",uc.mem_read(sprite+0x76,2))[0]
                rgba = tuple(reversed(uc.mem_read(sprite+0x64,4)))
                args = (depth,256+texture_id,*args,*rgba)
            if address in (0x505260,0x505580):
                args = args[:-4] + tuple(value & 255 for value in args[-4:])
            if address == 0x505b90:
                args = args[:8]+tuple(value & 255 for value in args[8:12])+args[12:]
            index = 0 if address == 0x410310 else 2
            x,y = (struct.unpack("<i",struct.pack("<I",word))[0] for word in args[index:index+2])
            args = args[:index]+(0,0)+args[index+2:]
            record = (address, args)
            if record not in lookup:
                lookup[record] = len(shapes)
                shapes.append(record)
            commands.append((lookup[record],x,y))
        elif address == 0x4db060:
            music.append(struct.unpack("<2I", uc.mem_read(sp+4,8)))
        elif address == 0x439e30:
            returned.append(struct.unpack("<I",uc.mem_read(sp+4,4))[0])
        elif address == 0x407870:
            group,texture_id = struct.unpack("<2I",uc.mem_read(sp+4,8))
            if group != 11 or texture_id >= 53: raise ValueError(("unexpected sprite atlas",group,texture_id))
        elif address == 0x41ed00:
            number = struct.unpack("<I",uc.mem_read(sp+4,4))[0]
            uc.reg_write(UC_X86_REG_EAX,resource+blocks[5]+number*8)
        elif address == 0x4501d0:
            uc.reg_write(UC_X86_REG_EAX,struct.unpack("<I",uc.mem_read(sp+4,4))[0])
        elif address == 0x41e190:
            pointer = struct.unpack("<I",uc.mem_read(sp+4,4))[0]
            path = bytes(uc.mem_read(pointer,64)).split(b"\0")[0].decode().replace(chr(92),"/").upper()
            voices.append((len(frames),path.removeprefix("DATA/")))
        else:
            origin = struct.unpack("<I",uc.mem_read(sp,4))[0]
            if origin == yield_return:
                phase_field = {"opening":0x30,"ending":0x31,"demo":0x32}[mode]
                phase = uc.mem_read(TASK+phase_field,1)[0]
                if not phases or phases[-1][1] != phase: phases.append([len(frames),phase])
                frames.append(tuple(commands))
                commands.clear()
            elif mode == "demo" and origin == 0x4e6c44:
                uc.emu_stop()
    for address in [*DRAW,0x422360,0x4db060,0x439e30,0x4501d0,0x41e190,0x407870,0x41ed00]:
        cpu.hook_add(UC_HOOK_CODE,observer,begin=address,end=address)
    sp = STACK+0xe000
    cpu.mem_write(sp,struct.pack("<I",STOP))
    cpu.reg_write(UC_X86_REG_ESP,sp)
    cpu.reg_write(UC_X86_REG_ECX,TASK)
    try:
        cpu.emu_start(entry,STOP,timeout=180_000_000)
    except Exception as exc:
        raise RuntimeError(f"original task at {cpu.reg_read(UC_X86_REG_EIP):08x}, frame {len(frames)}") from exc
    end = 0x422360 if mode == "demo" else STOP
    if cpu.reg_read(UC_X86_REG_EIP) != end or music != [(track,0)] or returned != ([] if successor is None else [successor]) or len(frames) != total:
        raise ValueError((len(frames),music,returned,hex(cpu.reg_read(UC_X86_REG_EIP))))
    # Store newly visible frames once. Identical adjacent lists share their byte offset.
    records = bytearray()
    for address,args in shapes:
        records.extend(struct.pack("<B",list(DRAW).index(address)))
        records.extend(struct.pack("<"+"I"*len(args),*args))
    offsets, content = [], bytearray()
    previous = None
    priorities = [(args[4] if address==0x410310 else args[0]) & 65535 for address,args in shapes]
    for issued in frames:
        # The draw queue is a head-inserted list per descending priority.
        frame = sorted(reversed(issued),key=lambda item: -priorities[item[0]])
        if previous != frame:
            offset = len(content)
            content.extend(struct.pack("<H",len(frame)))
            for shape,x,y in frame: content.extend(struct.pack("<Hhh",shape,x,y))
            previous = frame
        offsets.append(offset)
    if len(voices) != (10 if mode == "ending" else 0): raise ValueError(voices)
    if len(shapes)>65536: raise ValueError("draw dictionary exceeds 16-bit indices")
    speech = b"".join(struct.pack("<I",tick)+path.encode()+b"\0" for tick,path in voices)
    header = struct.pack("<4sIIII", b"ED01",len(shapes),len(frames),len(records),len(speech))
    packed = gzip.compress(header + speech + records + struct.pack("<"+"I"*len(offsets),*offsets) + content,compresslevel=9,mtime=0)
    # Python/zlib versions differ on the advisory gzip OS byte.
    packed = packed[:9] + b"\xff" + packed[10:]
    if report is not None:
        report.update(original_image_sha256=IMAGE_SHA,frame_count=len(frames),phase_starts=phases,
                      music=track,voice_calls=voices,successor="repeat" if successor is None else successor,
                      bytes=len(packed),timeline_sha256=hashlib.sha256(packed).hexdigest())
    return packed


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("mode",choices=MODES)
    parser.add_argument("--check",action="store_true",help="Compare the shipped timeline without writing it")
    parser.add_argument("--report",type=Path)
    args = parser.parse_args()
    report = {}
    payload = export(args.mode,report)
    path = ROOT/"prototype/data"/(args.mode+"_timeline.gz")
    if args.check:
        if payload != path.read_bytes(): raise ValueError("shipped timeline differs")
    else:
        path.write_bytes(payload)
    if args.report: args.report.write_text(json.dumps(report,indent=2)+"\n",encoding="utf8")
    print(args.mode,len(payload),report["timeline_sha256"])
