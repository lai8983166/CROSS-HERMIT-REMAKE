"""Sample the original game inside the already-qualified Windows guest only.

Stage alongside the M3 m3-ui.py observer in C:/ChaomofaWorker. Use the
guest's pythonw.exe with a filename label and an optional duration in seconds.
"""
import argparse
import ctypes
import hashlib
import json
import runpy
import struct
import sys
import time
from pathlib import Path


def observe(label, seconds):
    root = Path('C:/ChaomofaWorker')
    if not label.isascii() or not label.isalnum():
        raise ValueError('use an alphanumeric output label')
    sys.argv = ['m3-ui.py', 'snap']
    guest = runpy.run_path(str(root / 'm3-ui.py'))
    if Path(guest['buf'].value).resolve() != guest['exe'].resolve():
        raise ValueError('original guest executable differs')
    kernel = guest['k']
    handle = kernel.OpenProcess(0x1010, False, guest['pid'].value)
    if not handle:
        raise OSError(ctypes.get_last_error())
    read = guest['read']
    read.__globals__['h'] = handle

    def fields(address, fmt):
        return struct.unpack('<' + fmt, read(address, struct.calcsize('<' + fmt)))

    def state():
        return [*fields(0x7a528c, '4h'), *fields(0x7a5260, 'h'), *fields(0x7a528a, 'h'),
                fields(0x7a55f6, '3h'), read(0x7d4f3c, 16).hex(), *fields(0x7e17e8 + 0x4a0 + 0xc, 'B')]

    def digest(address, length):
        return hashlib.sha256(read(address, length)).hexdigest()

    path = root / ('m5-original-' + label)
    try:
        stop = time.monotonic() + seconds
        previous = None
        with path.with_suffix('.jsonl').open('x') as stream:
            while True:
                current = state()
                if current != previous:
                    stream.write(json.dumps(current) + '\n')
                    stream.flush()
                    previous = current
                if time.monotonic() >= stop:
                    break
                time.sleep(.012)
        summary = dict(state=state(), pid=guest['pid'].value, live_roles=digest(0x7e17e8, 65*0x4a0),
                       classes=digest(0x7f7c18, 0x11730), items=digest(0x7aacac, 720),
                       package=digest(0x7cf34c, 65*0x124), raw_date=fields(0x7a528e, '2h'))
        with path.with_suffix('.json').open('x') as stream:
            json.dump(summary, stream)
    finally:
        kernel.CloseHandle(guest['W'].HANDLE(handle))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('label')
    parser.add_argument('seconds', type=int, nargs='?', default=0)
    args = parser.parse_args()
    observe(args.label, args.seconds)
