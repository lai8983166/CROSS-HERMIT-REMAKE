"""Run isolated tactics VM paths in Unicorn. No desktop, VM guest or save access.

Use python -B devtools/mechanism_vm7_probes.py. Only the emulator's private
memory is written. The input is the analysis image and installed scripts.
"""
from collections import Counter
from hashlib import sha256
from pathlib import Path
from struct import pack, unpack
import json

from unicorn import Uc, UcError, UC_ARCH_X86, UC_HOOK_CODE, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

if __package__:
    from .mechanism_vm7 import _load, _need, _paths
else:
    from mechanism_vm7 import _load, _need, _paths


ROOT = Path(__file__).resolve().parents[1]
SOURCE = '588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005'
TASK, WORK, FILE, MAP, RECORD = 0x2000000, 0x2200000, 0x2210000, 0x2250000, 0x2260000
CTRL, VM, SHARED = TASK+0x190, 0x7d7c28, 0x809348
STACK, RETURN = 0x23f0000, 0x23ff000
SCRIPT = ROOT/'CROSS HERMIT/CROSS HERMIT/DATA/TACTICS/SCRIPT'


class Probe:
    def __init__(self):
        image = (ROOT/'analysis/hermit_game.exe').read_bytes()
        _need(sha256(image).hexdigest() == SOURCE, 'original executable')
        self.uc = u = Uc(UC_ARCH_X86, UC_MODE_32)
        u.mem_map(0x400000, (len(image)+4095) & ~4095)
        u.mem_write(0x400000, image)
        u.mem_map(TASK, 0x400000)
        self.events = []
        self.cases = {}
        # lstrcmpA only tests equality to the dmf sentinel. Check arguments
        # before returning nonzero. The GetTickCount value is unused.
        self.put(0x592278, 'I', RETURN+16)
        self.put(0x592210, 'I', RETURN+32)
        for target in (RETURN+16, RETURN+32, 0x47fcf0, 0x480320, 0x424f80):
            u.hook_add(UC_HOOK_CODE, self.boundary, begin=target, end=target)
        self.put(0x7a49f4, 'II', TASK, WORK)
        self.put(0x7a49fc, 'II', 0, 0)
        self.put(0x7f4491, 'B', 0)
        self.put(TASK+0x60, 'II', WORK, FILE)
        self.put(CTRL+0x117c38, 'I', TASK)
        self.put(TASK+0x2a494, 'I', MAP)
        self.put(MAP+4, 'HH', 64, 96)
        for slot in (23, 204, 205, 248):
            unit = TASK+0x80c7c+slot*0x520
            self.put(unit, 'HH', 1, slot)
            self.put(unit+0x258, 'I', RECORD)
        self.put(RECORD+0xf, 'B', 1)
        self.put(RECORD+0xc, 'H', 1)
        self.package = None

    def put(self, addr, fmt, *values):
        self.uc.mem_write(addr, pack('<'+fmt, *values))

    def word(self, addr, fmt='I'):
        return unpack('<'+fmt, self.uc.mem_read(addr, dict(I=4, H=2, B=1)[fmt]))[0]

    def boundary(self, u, pc, size, opaque):
        sp = u.reg_read(UC_X86_REG_ESP)
        dest = self.word(sp)
        if pc == 0x424f80:
            raise ValueError(f'original assertion from {dest:X}')
        if pc == RETURN+16:
            _need(dest == 0x45521c and self.word(sp+8) == 0x59a60c and
                  u.mem_read(self.word(sp+4), 4) != b'dmf\0', 'lstrcmpA')
            pop, value = 8, 1
        elif pc == RETURN+32:
            _need(dest == 0x45528d, 'GetTickCount')
            pop, value = 0, 0
        else:
            # No live unit placement or command pool. Record the boundary;
            # the caller ignores the placement count and the command result.
            pop, value = (16 if pc == 0x47fcf0 else 8), 0
            self.events.append((pc, tuple(self.word(sp+i) for i in range(4, pop+1, 4))))
        u.reg_write(UC_X86_REG_ESP, sp+4+pop)
        u.reg_write(UC_X86_REG_EAX, value)
        u.reg_write(UC_X86_REG_EIP, dest)

    def call(self, pc, *args, this=TASK):
        u = self.uc
        self.put(STACK, 'I'*(len(args)+1), RETURN, *args)
        u.reg_write(UC_X86_REG_ESP, STACK)
        u.reg_write(UC_X86_REG_ECX, this)
        try:
            u.emu_start(pc, RETURN, count=2000000)
        except UcError as error:
            raise ValueError(f'{pc:X} stopped at {u.reg_read(UC_X86_REG_EIP):X}') from error
        _need(u.reg_read(UC_X86_REG_EIP) == RETURN, f'{pc:X} exhausted')
        return u.reg_read(UC_X86_REG_EAX)

    def reset(self, name, slot=23):
        if self.package != name:
            data = (SCRIPT/f'{name}.BIN').read_bytes()
            _need(len(data) < MAP-FILE, 'package size')
            self.uc.mem_write(FILE, data)
            self.package = name
        self.uc.mem_write(VM, bytes(0x9500))
        self.uc.mem_write(WORK, bytes(0x2500))
        self.uc.mem_write(SHARED, bytes(160))
        self.uc.mem_write(0x7f7c18, bytes(1024))
        self.put(0x7f4488, 'H', int(name[1:]) if name[1:].isdigit() else 0)
        self.put(TASK+0x43, 'B', 0)
        self.put(CTRL+0x2e70c, 'II', 123, 0)
        self.put(WORK+0x24bc, 'I', slot)
        self.call(0x496bc0)
        self.call(0x455310)
        self.call(0x455810)
        self.call(0x4567f0)
        self.events.clear()

    def check_segments(self):
        requests, commands = Counter(), Counter()
        zero_pass = {('T0001', 0, 27): 0, ('T0001', 1, 2): 0,
                     ('T0007', 1, 2): 0, ('T0011', 1, 1): 1}
        for key, start, rows in _load(ROOT):
            if rows[-1].op != 19:
                continue
            name, g, i = key
            self.cases[key] = (start, rows)
            self.reset(name)
            if name == 'T0048' and 20 <= i <= 23:
                # Independent invocation has no earlier scene setup. Use the
                # four explicit delay pairs from the scene 50 branch, +5D8.
                self.put(0x7f4488, 'H', 50)
                self.put(SHARED+0x28, '8h', 1800, 3600, 2700, 2700, 3600, 7200, 5400, 5400)
            gate = _paths(rows)[2]
            expected = zero_pass[key] if gate == '有条件' else int(gate == '是')
            try:
                result = self.call(0x4551c0, g, i)
            except Exception as error:
                raise RuntimeError(f'{key} +{self.word(VM+0x1c):X}') from error
            _need(result == self.word(WORK, 'B') == self.word(WORK+1, 'B') == expected, key)
            _need(self.word(VM+0x92e1, 'B') == self.word(VM+4, 'B') == 0, 'precheck exit')
            requests[result] += 1
            commands.update(f'{pc:X}' for pc, _ in self.events)
            if key == ('T0086', 1, 1):
                _need([self.word(0x7f7c18+40), self.word(0x7f7d18+20, 'H'),
                       self.word(0x7f7e18+10, 'B'), self.word(0x7f7f18)] ==
                      [777, 6, 7, 0x80200000], 'T0086 system writes')
                _need(self.word(WORK+0x1c, 'B') == 1, '114 is on the other branch')
            if g and name in ('T0014', 'T0015', 'T0037', 'T0040'):
                _need(self.word(SHARED+0x28, 'H') == 23 and self.word(SHARED+0x78) == 0x80000000,
                      'precheck stores slot')
            if g and name == 'T0001' and i in (2, 3):
                _need(self.word(SHARED+0x50+i-1, 'B') == 1 and
                      self.events == [(0x480320, (1, TASK+0x80c7c+23*0x520))], 'precheck command')
        _need(requests == {0: 98, 1: 257}, requests)
        _need(commands == {'480320': 2, '47FCF0': 4}, commands)
        return dict(requests=dict(requests), boundaries=dict(commands))


    def check_alternatives(self):
        self.reset('T0001')
        self.put(SHARED+0x78, 'I', 0x48000000)  # bit 1 and bit 4
        _need(self.call(0x4551c0, 0, 27) == self.call(0x4551c0, 1, 2) == 1, 'T0001')
        _need(not self.events and self.word(SHARED+0x51, 'B') == 0, 'T0001 requests first')
        self.reset('T0007', 248)
        self.call(0x497210, 2, 1)
        _need(self.call(0x4551c0, 1, 2) == 1 and self.word(WORK+0x21, 'B') == 0, 'T0007')
        self.reset('T0011')
        for old in (8, 9, 127, 128, 255):
            self.put(SHARED+0x50, 'B', old)
            result = self.call(0x4551c0, 1, 1)
            _need(result == int(old in (8, 128, 255)) and
                  self.word(SHARED+0x50, 'B') == ((old+1) & 255), ('T0011', old))
        return 8

    def check_cells(self):
        self.reset('T0014')
        slot = 23
        unit = TASK+0x80c7c+slot*0x520
        self.put(unit+0x2ec, 'II', 48 << 16, 24 << 16)
        self.put(unit+0x4e7, '4B', 1, 1, 1, 1)
        self.put(MAP+18+65*6, 'B', 2)
        self.put(RECORD+0xa4, 'B', 3)
        self.uc.mem_write(CTRL+0x2e714, bytes(0x800))
        # Standing still, then a crossing with the switch off. Both count.
        self.call(0x430400, unit, this=CTRL)
        self.put(unit+0x4e9, 'B', 0)
        self.call(0x430400, unit, this=CTRL)
        _need(self.call(0x430c90, 2, 3, this=CTRL) == 2 and
              self.word(SHARED+0x78) == 0, 'occupancy')
        # Raw ID 2 maps to 1. Only 2 is open. The mask is taken from 1.
        self.call(0x497350, 2, 1)
        self.call(0x497210, 2, 1)
        self.call(0x4972b0, 1, 1)
        self.call(0x430400, unit, this=CTRL)
        _need(self.word(unit+0x4e6, 'B') == 1 and self.word(SHARED+0x78) == 0, 'side mask')
        self.call(0x4972b0, 1, 8)
        self.call(0x430400, unit, this=CTRL)
        _need(self.word(SHARED+0x78) == 0, 'remembered event')
        self.put(unit+0x4e6, 'B', 0)
        self.call(0x430400, unit, this=CTRL)
        _need(self.word(SHARED+0x78) == 0x80000000 and self.word(SHARED+0x28, 'H') == slot
              and self.call(0x430c90, 2, 3, this=CTRL) == 5
              and self.call(0x430c90, 1, 3, this=CTRL) == 0
              and self.word(TASK+0x43, 'B') == 0, 'crossing writes without playback')
        self.put(RECORD+0xa4, 'B', 0)
        return 5

    def check_centers(self):
        requests = []

        def observe(u, pc, size, opaque):
            sp = u.reg_read(UC_X86_REG_ESP)
            requests.append((self.word(VM+0x4c), self.word(VM+0x50),
                             tuple(self.word(sp+i) for i in (8, 12, 16))))

        hook = self.uc.hook_add(UC_HOOK_CODE, observe, begin=0x4988d0, end=0x4988d0)
        for package, index in (('T0014', 21), ('T0021', 20), ('T0154', 20)):
            requests.clear()
            for seed in range(8):
                self.reset(package)
                self.put(SHARED+0x78, 'I', 0x80000000)
                self.put(CTRL+0x2e70c, 'I', seed)
                _need(self.call(0x4551c0, 0, index) == 0 and len(requests) == seed+1,
                      ('center', package, seed))
            actual = tuple(set(values) for values in zip(*requests))
            expected = (({0}, {0, 1, 2}, {(101, 129, 3)}) if index == 21 else
                        ({20, 21, 22, 23, 24, 26}, {0, 1}, {(3, 143, 3)}))
            _need(actual == expected, (package, actual))
        self.uc.hook_del(hook)
        return 24

    def check_timers(self):
        self.reset('T0001')
        once, repeat = WORK+0x20ec, WORK+0x2170
        self.call(0x455420, 0, 0, 20, 1)
        self.call(0x455420, 1, 0, 21, 1)
        self.call(0x455560)
        _need(self.word(once+4) == 1, 'timer disabled')
        self.call(0x455160, 1)
        self.call(0x455560)
        _need(self.word(once, 'B') == 255 and self.word(once+12) == 1 and
              self.word(TASK+0x43, 'B') == 0, 'first expiration only')
        self.call(0x455560)
        _need(self.word(once+8, 'B') == 255, 'next expiration')
        self.reset('T0080')
        self.call(0x455160, 1)
        # Change the slot number deliberately to exercise the index mismatch.
        self.call(0x4558e0, 0, 0, 2, 100)
        self.call(0x4558e0, 1, 0, 3, 1)
        prechecked = []

        def observe(u, pc, size, opaque):
            sp = u.reg_read(UC_X86_REG_ESP)
            prechecked.append((self.word(sp+4), self.word(sp+8)))

        hook = self.uc.hook_add(UC_HOOK_CODE, observe, begin=0x4551c0, end=0x4551c0)
        self.call(0x455950)
        self.uc.hook_del(hook)
        start, _ = self.cases['T0080', 0, 2]
        _need(prechecked == [(0, 3)] and self.word(VM+12) == FILE+start and
              self.word(repeat+8) == 100 and self.word(repeat+20) == 0, 'repeat slot 0')
        self.call(0x455950)
        _need(self.word(repeat+8) == 100, 'timer paused during playback')
        self.put(TASK+0x43, 'B', 0)
        self.call(0x455950)
        _need(self.word(repeat+8) == 99 and self.word(repeat+20) == 0xffffffff, 'zero underflow')
        return 6

    def check_reinforcement(self):
        self.load_work(('T0007', 0, 1), 0x2e8)
        self.resume()
        first = WORK+0x2234
        _need(self.word(first+12) == 43200, 'reinforcement registered')
        self.put(TASK+0x43, 'B', 0)
        self.call(0x455160, 1)
        self.put(first+12, 'I', 1)  # jump to the last tick of this timer
        calls = []

        def observe(u, pc, size, opaque):
            sp = u.reg_read(UC_X86_REG_ESP)
            calls.append(tuple(self.word(sp+i) for i in (4, 8, 12, 16)))

        hook = self.uc.hook_add(UC_HOOK_CODE, observe, begin=0x4988d0, end=0x4988d0)
        self.call(0x455ec0)
        self.uc.hook_del(hook)
        _need(calls == [(16, 12, 82, 3)] and self.word(first, 'B') == 255,
              ('delayed center', calls))
        return calls[0]

    def load_work(self, key, pc):
        name, g, i = key
        self.reset(name)
        self.call(0x4549d0, 0, g, i, 0, 0, 1, 0)
        self.call(0x4ce030, this=VM)  # suppress rendering only
        start, rows = self.cases[key]
        r = next(r for r in rows if r.pc == pc)
        _need(self.word(VM+12) == FILE+start and self.word(VM+16) == FILE+rows[0].pc, key)
        self.put(VM+0x1c, 'I', pc-rows[0].pc)
        self.call(0x4ce8f0, this=VM)
        _need(self.word(VM+0x20, 'H') == 4 and
              self.word(VM+0x1c) == pc+r.size-rows[0].pc, 'work wait')

    def resume(self):
        old = self.word(VM+0x1c)
        _need(self.word(0x7e0f08, 'B') == 0, 'still busy')
        self.call(0x4ce8f0, this=VM)
        _need(self.word(VM+0x20, 'H') == 0 and self.word(VM+0x1c) == old, 'resume')

    def check_waits(self):
        endpoints = []
        for key, pc, frames, up in [
                (('T0001', 0, 1), 0x3e0, 60, True), (('T0001', 0, 1), 0x532, 60, False),
                (('T0080', 0, 2), 0x8c8, 30, True), (('T0080', 0, 2), 0x824, 30, False)]:
            self.load_work(key, pc)
            for tick in range(frames):
                self.call(0x4ce8f0, this=VM)
                _need(self.word(VM+0x20, 'H') == 4 and self.word(0x7e0f08, 'B') == 1,
                      ('VM advanced before complete', tick))
                self.call(0x497aa0)
            amount = self.word(WORK+0x2490)
            endpoints.append(amount)
            step = 38912 // frames
            _need(amount == (step*frames if up else 38912-step*frames) and
                  self.word(WORK+0x249a, 'B') == (2 if up else 0), 'transition')
            self.resume()
        self.load_work(('T0001', 0, 1), 0x2fc)
        _need(self.word(WORK+0x1e, 'H') == 1, 'mask')
        self.resume()
        self.put(TASK+0x2a49e, 'HH', 496, 411)  # target already in the viewport cell
        self.load_work(('T0001', 0, 1), 0x53a)
        self.resume()
        self.put(TASK+0x2a49e, 'HH', 0, 0)
        self.load_work(('T0001', 0, 1), 0x53a)
        _need(self.word(0x7e0f08, 'B') == 1 and self.word(WORK+0x24a8, 'B') == 1, 'camera')
        self.put(WORK+0x24b0, 'II', 496 << 16, 411 << 16)
        self.call(0x498310)
        self.resume()
        self.load_work(('T0005', 0, 20), 0x2a00)
        _need(self.word(0x7e0f08, 'B') == 1 and self.word(WORK+0x2434, 'B') == 1, 'overlay')
        self.put(WORK+0x2436, 'B', 5)
        self.call(0x4563d0)
        self.resume()
        return endpoints


def run():
    probe = Probe()
    summary = probe.check_segments()
    summary.update(alternatives=probe.check_alternatives(), cells=probe.check_cells(),
                   timer_steps=probe.check_timers(), transition_amounts=probe.check_waits(),
                   center_samples=probe.check_centers(), delayed_group=probe.check_reinforcement())
    return summary


if __name__ == '__main__':
    print(json.dumps(run(), sort_keys=True))
