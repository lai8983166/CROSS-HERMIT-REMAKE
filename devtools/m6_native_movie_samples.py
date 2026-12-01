"""Read the original movie worker's clock and capture representative frames in the qualified guest."""
import ctypes as C
from ctypes import wintypes as W
import hashlib
import json
from pathlib import Path
import struct
import sys
import time
import traceback

ROOT = Path('C:/ChaomofaWorker')
sys.path.insert(0, str(ROOT / 'project'))
from devtools.native_input_isolation import require_qualified_guest
from PIL import Image

MOVIES = {
    'opening': (0, 0x8097a0, 0x30),
    'demo': (23, 0x809794, 0x32),
    'ending': (18, 0x809798, 0x31),
}
ORIGINAL = ROOT / 'project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT/CROSS HERMIT.EXE'


class Screen:
    """Preallocate a DIB so clock reads enclose only the desktop copy."""
    def __init__(self):
        self.user=C.windll.user32
        self.gdi=C.windll.gdi32
        self.user.SetProcessDPIAware()
        self.width=self.user.GetSystemMetrics(0)
        self.height=self.user.GetSystemMetrics(1)
        if (self.width,self.height)!=(1024,768):
            raise RuntimeError('unexpected original guest presentation size')
        for fn in (self.user.GetDC,self.gdi.CreateCompatibleDC,self.gdi.CreateDIBSection,self.gdi.SelectObject):
            fn.restype=W.HANDLE
        self.dc=W.HANDLE(self.user.GetDC(0))
        self.copy=W.HANDLE(self.gdi.CreateCompatibleDC(self.dc))
        header=struct.pack('<IiiHHIIiiII',40,self.width,-self.height,1,32,0,0,0,0,0,0)
        self.data=C.c_void_p()
        self.bitmap=W.HANDLE(self.gdi.CreateDIBSection(self.dc,header,0,C.byref(self.data),None,0))
        self.previous=W.HANDLE(self.gdi.SelectObject(self.copy,self.bitmap))
        if not self.data.value:
            raise RuntimeError('guest screen buffer unavailable')

    def grab(self):
        if not self.gdi.BitBlt(self.copy,0,0,self.width,self.height,self.dc,0,0,0xcc0020):
            raise OSError('guest desktop copy failed')
        self.gdi.GdiFlush()

    def image(self):
        data=C.string_at(self.data,self.width*self.height*4)
        return Image.frombytes('RGB',(self.width,self.height),data,'raw','BGRX')

    def close(self):
        self.gdi.SelectObject(self.copy,self.previous)
        self.gdi.DeleteObject(self.bitmap)
        self.gdi.DeleteDC(self.copy)
        self.user.ReleaseDC(0,self.dc)


def sample(movie, label, targets):
    require_qualified_guest()
    kernel = C.windll.kernel32
    kernel.OpenProcess.restype = W.HANDLE
    kernel.OpenThread.restype = W.HANDLE
    user = C.windll.user32
    pid = W.DWORD()
    window = user.GetForegroundWindow()
    user.GetWindowThreadProcessId(window, C.byref(pid))
    process = W.HANDLE(kernel.OpenProcess(0x1010, False, pid.value))
    thread = None
    screen = None
    try:
        path = C.create_unicode_buffer(1024)
        size = W.DWORD(len(path))
        if not kernel.QueryFullProcessImageNameW(process, 0, path, C.byref(size)) or Path(path.value).resolve() != ORIGINAL.resolve():
            raise RuntimeError('foreground does not belong to the original guest executable')
        if hashlib.sha256(ORIGINAL.read_bytes()).hexdigest() != '030dca584a3a0b20751a72609f7acc823e8d79d820cebf1fcde8be6a791a9df7':
            raise RuntimeError('original executable identity differs')

        def read(address, length):
            buffer = C.create_string_buffer(length)
            count = C.c_size_t()
            if not kernel.ReadProcessMemory(process, C.c_void_p(address), buffer, length, C.byref(count)) or count.value != length:
                raise OSError(f'cannot read {address:#x}+{length:#x}')
            return buffer.raw

        def word(address):
            return struct.unpack('<I', read(address, 4))[0]

        selector, slot, phase_offset = MOVIES[movie]
        control = word(0x7a4a00)
        deadline = time.monotonic() + 550
        entry={'opening':0x5063a0,'demo':0x4e3ae0,'ending':0x4fb430}[movie]
        while True:
            try:
                task=word(slot)
                if (word(control+0x30)==selector and task and word(word(task))==entry
                        and read(task+phase_offset,1)[0]<30 and word(task+0x24)):
                    break
            except OSError:
                pass
            if time.monotonic() >= deadline:
                raise TimeoutError('requested original movie did not start')
            time.sleep(.02)
        thread = W.HANDLE(kernel.OpenThread(0x40, False, word(task + 0x24)))
        info = C.create_string_buffer(48)
        if C.windll.ntdll.NtQueryInformationThread(thread, 0, info, len(info), None):
            raise RuntimeError('movie worker thread information unavailable')
        teb64 = struct.unpack_from('<Q', info.raw, 8)[0]
        wow_offset = struct.unpack('<i', read(teb64 + 0x180c, 4))[0]
        teb32 = teb64 + wow_offset
        if word(teb32 + 0x18) != teb32:
            raise RuntimeError('movie worker WOW64 TEB identity differs')
        top, bottom = struct.unpack('<II', read(teb32 + 4, 8))
        bottom = max(bottom, top - 65536)
        stack = read(bottom, top-bottom)
        # ThreadStart invokes the movie vtable at 421F88. In each movie
        # [ebp-4] owns this task and [ebp-0xC] holds the cumulative frame.
        candidates = [i for i in range(12, len(stack)-4, 4)
                      if stack[i:i+4] == struct.pack('<I', 0x421f8a)
                      and stack[i-8:i-4] == struct.pack('<I', task)]
        if len(candidates) != 1:
            raise RuntimeError(f'original movie stack return/this identity: {candidates}')
        clock = bottom+candidates[0]-16
        report = dict(movie=movie, selector=selector, observer='qualified guest GDI and read-only worker clock',
                      task=task, thread=word(task+0x24), clock=clock, initial_tick=word(clock), samples=[])
        destination = ROOT / ('m6-'+label+'.json')
        destination.write_text(json.dumps(report))
        if movie=='ending' and not targets:
            report['voices']=[]
            seen=set()
            while word(control+0x30)==selector and time.monotonic()<deadline:
                if read(task+phase_offset,1)==b'\x03':
                    before=word(clock)
                    flags=read(task+0x39,10)
                    after=word(clock)
                    for i,value in enumerate(flags):
                        if value==2 and i not in seen:
                            seen.add(i)
                            report['voices'].append(dict(index=i,before=before,after=after,epoch=time.time()))
                            destination.write_text(json.dumps(report))
                if len(seen)==10:
                    break
                time.sleep(.004)
            if len(seen)!=10:
                raise RuntimeError('not all ten native voice states reached the play branch')
        if targets:
            screen=Screen()
        for target in targets:
            while word(clock)<target:
                if time.monotonic()>deadline or word(control+0x30)!=selector:
                    raise RuntimeError('movie finished before a requested sample')
                time.sleep(.01)
            best = None
            for unused in range(10):
                if user.GetForegroundWindow()!=window or word(control+0x30)!=selector:
                    raise RuntimeError('original guest lost the movie foreground')
                before = word(clock)
                at = time.time()
                screen.grab()
                after = word(clock)
                if 0<=after-before and (best is None or after-before < best[1]-best[0]):
                    best=(before,after,at,screen.image())
                if before==after:
                    break
            if best is None:
                raise RuntimeError('movie clock was discontinuous during screen acquisition')
            before,after,at,frame=best
            name=f'm6-{label}-{target}.png'
            frame.save(ROOT/name)
            report['samples'].append(dict(target=target,before=before,after=after,epoch=at,
                                          phase=read(task+phase_offset,1)[0],file=name))
            destination.write_text(json.dumps(report))
    finally:
        if screen: screen.close()
        if thread: kernel.CloseHandle(thread)
        kernel.CloseHandle(process)


if __name__ == '__main__':
    movie, label, *targets = sys.argv[1:]
    if movie not in MOVIES or not label.isalnum():
        raise ValueError('invalid guest sample request')
    try:
        sample(movie,label,[int(x) for x in targets])
    except Exception:
        (ROOT/('m6-'+label+'.error')).write_text(traceback.format_exc())
        raise
