"""Branch fixtures for mechanism_entry7.py. No file I/O by the guest, UI or network.

Each fixture enters the specified function or a suffix with a synthetic EBP.
We run only the selected original callees (live). The others are intercepted
at the call instruction and receive the supplied EAX or zero. The original
stack checks run, including the calling convention around each stub.
"""
from collections import Counter
from hashlib import sha256
from pathlib import Path
from struct import pack, unpack, unpack_from

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_EBP, UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

if __package__:
    from .mechanism_entry7 import IMAGE, BASE, TITLES, rectangles, need, save_exit
else:
    from mechanism_entry7 import IMAGE, BASE, TITLES, rectangles, need, save_exit

CTRL, INPUT, TASK = 0x2000000, 0x2010000, 0x2100000
STACK, FRAME, END = 0x23f0000, 0x23f1000, 0x23ff000
VM = 0x7d7c28

# thiscall / stdcall callee stack pops in bytes. C calls clean up in the guest.
POPS = {
    0x422360: 4, 0x415480: 8, 0x41f4e0: 4, 0x45fa70: 4, 0x4611a0: 4, 0x462910: 4,
    0x464180: 4, 0x460dd0: 4, 0x460d50: 4, 0x460e90: 4, 0x462530: 4, 0x4624b0: 4,
    0x4625f0: 4, 0x463da0: 4, 0x463d20: 4, 0x463e60: 4, 0x4415e0: 4, 0x4ce210: 8,
    0x4cd700: 8, 0x41da10: 4, 0x41da80: 4, 0x40d6c0: 4, 0x40d390: 16, 0x41e190: 8,
    0x4501d0: 4, 0x4500b0: 4, 0x410830: 4, 0x410870: 4, 0x4998b0: 4, 0x415040: 4,
    0x473dc0: 4, 0x4079c0: 8,
}
IMPORTS = {0x439e99: 4, 0x439ec2: 4, 0x49e44a: 16, 0x4e2f92: 8, 0x4e30a8: 8}


class Branches:
    def __init__(self, image):
        need(sha256(image).hexdigest() == IMAGE, 'probe executable')
        self.image = image
        self.u = Uc(UC_ARCH_X86, UC_MODE_32)
        self.u.mem_map(BASE, (len(image)+4095) & ~4095)
        self.u.mem_write(BASE, image)
        self.u.mem_map(CTRL, 0x400000)
        self.put(0x7a49fc, 'II', INPUT, CTRL)
        self.u.hook_add(UC_HOOK_CODE, self.step)
        self.cover = Counter()

    def put(self, addr, fmt, *args):
        self.u.mem_write(addr, pack('<'+fmt, *args))

    def read(self, addr, fmt='I'):
        return unpack('<'+fmt, self.u.mem_read(addr, {'b': 1, 'B': 1, 'h': 2, 'H': 2}.get(fmt, 4)))[0]

    def step(self, uc, pc, size, unused):
        if pc == self.stop:
            uc.emu_stop()
            return
        need(pc != 0x56ce83, ('stack', hex(self.start), self.calls[-5:]))
        if pc == self.countdown:
            addr = uc.reg_read(UC_X86_REG_EBP)-16
            need(self.read(addr) == 0xe4c, 'title countdown')
            self.put(addr, 'I', 1)
        if size == 5 and self.image[pc-BASE] == 0xe8:
            dest = pc + 5 + unpack_from('<i', self.image, pc-BASE+1)[0]
            sp = uc.reg_read(UC_X86_REG_ESP)
            self.calls.append((pc, dest, self.read(sp), self.read(sp+4)))
            if dest in self.live or dest in (0x439e30, 0x56ce80):
                return
            value = self.results.get(dest, 0)
            if dest == 0x42ae70:
                self.put(self.read(sp+4), 'I', self.length)
            if dest == 0x42aec0:
                need(self.read(sp+8) == 40 and self.read(sp+4) == 0x809320, 'option size')
            uc.reg_write(UC_X86_REG_EAX, value & 0xffffffff)
            pop = POPS.get(dest, 0)
        elif pc in IMPORTS:
            pop = IMPORTS[pc]
            sp = uc.reg_read(UC_X86_REG_ESP)
            if pc in (0x439e99, 0x439ec2):
                need(self.read(sp) == CTRL+0x14, 'request lock')
        else:
            return
        uc.reg_write(UC_X86_REG_ESP, sp+pop)
        uc.reg_write(UC_X86_REG_EIP, pc+size)

    def run(self, group, start, *, live=(), results=None, args=(), obj=TASK, stop=END,
            pending=0, choice=99, countdown=0):
        self.start, self.stop, self.live, self.calls = start, stop, live, []
        self.countdown = countdown
        self.results = results or {}
        self.put(CTRL+0x2c, 'II', pending, choice)
        self.put(CTRL+0x8e0, 'I', 0)
        self.put(STACK, 'I'*(1+len(args)), END, *args)
        self.put(FRAME-4, 'I', obj)
        self.put(FRAME+8, 'I', args[0] if args else 0)
        self.u.reg_write(UC_X86_REG_EBP, FRAME)
        self.u.reg_write(UC_X86_REG_ESP, STACK)
        self.u.reg_write(UC_X86_REG_ECX, obj)
        self.u.emu_start(start, END, count=30000)
        pc = self.u.reg_read(UC_X86_REG_EIP)
        need(pc == stop, f'incomplete {start:X}→{pc:X} {self.calls[-4:]}')
        self.cover[group] += 1
        return self.u.reg_read(UC_X86_REG_EAX)

    def expect_request(self, n):
        posted = [arg for _, dest, arg, _ in self.calls if dest == 0x439e30]
        need(posted == ([] if n is None else [n]) and self.read(CTRL+0x2c) == int(n is not None)
             and self.read(CTRL+0x30) == (99 if n is None else n), (hex(self.start), posted, n))


def dispatcher(b):
    # All cases and default. Register/load/UI calls stop at the original call boundary.
    target = [0x506150, 0x45e8d0, 0x460040, 0x44d280, 0, 0, 0x4d1820, 0x49f570, 0x4a16c0,
              0x4aba70, 0x4b9120, 0x4bd6f0, 0x4c1d30, 0x4d9f30, 0x4439d0, 0x443ac0,
              0x451080, 0x42fcd0, 0x4fb1e0, 0, 0x45a2c0, 0, 0x4d1820, 0x4e3890, 0x4d1820]
    factories = set(target) | {0x4b89a0}
    for pending, n in [(1, n) for n in (*range(26), 0xffffffff)] + [(0, 9), (2, 9)]:
        b.run('dispatch', 0x49e2b0, live={0x49e880}, pending=pending, choice=n)
        active = pending == 1 and n < len(target)
        want = [target[n]] if active and target[n] else []
        if active and n == 9:
            want.append(0x4b89a0)
        actual = [dst for _, dst, *_ in b.calls if dst in factories]
        loads = [(pc, v) for pc, dst, _, v in b.calls if dst == 0x4ce210]
        need(actual == want and b.read(CTRL+0x2c) == (0 if pending == 1 else pending)
             and b.read(CTRL+0x30) == n, (pending, n))
        need(loads == {22: [(0x49e404, 22)], 24: [(0x49e4a5, 0xffffffff)]}.get(n, []), 'loader')
    for value in (-1, 7, 8, 9, 18, 22, 24, 127):
        b.put(VM+0x92dc, 'i', 18)
        b.run('return_field', 0x4ce560, args=(0, value & 0xffffffff), obj=VM)
        need(b.read(VM+0x92dc, 'i') == (18 if value == 127 else value), 'VM value')


def titles(b):
    for _, outer, inner, loop, hit, base, actions, scenes in TITLES:
        boxes = rectangles(b.image, base, len(actions)-1)
        for i, (x, y, w, h) in enumerate(boxes):
            for a, c in ((x, y+1), (x+w, y+1), (x+1, y), (x+1, y+h), (x+1, y+1), (x+w-1, y+h-1)):
                b.put(INPUT+0x196c, 'ii', a, c)
                matches = [j for j, (l, t, width, height) in enumerate(boxes)
                           if l < a < l+width and t < c < t+height]
                need(b.run('hit', hit) == (matches or [0xffffffff])[0], (hit, i, a, c))
        for i, result in enumerate(actions):
            if i < len(boxes):
                x, y, *_ = boxes[i]
                b.put(INPUT+0x196c, 'ii', x+1, y+1)
            b.put(INPUT+0x199c, 'I', 1)
            b.put(TASK+0x30, 'I', 1)
            b.put(0x7f4488, 'h', -1)
            # Stop nested pages on their first display call: the outer switch
            # has not run. The four selectors share the same timer prologue.
            stop = {0x460410: 0x46062e, 0x461a70: 0x461d0d, 0x463250: 0x463565}.get(outer)
            b.run('title', outer, live={inner, loop, hit}, results={0x4db270: 1},
                  countdown=loop+0x24 if i == len(boxes) else 0,
                  stop=stop if result == '子页' else END)
            b.expect_request(result if isinstance(result, int) else None)
            need(sum(dst == hit for _, dst, *_ in b.calls) == int(i < len(boxes)), 'hit or timeout')
            need(b.read(CTRL+0x8e0) == int(result == '退出'), (outer, i))
            need([v for _, dst, v, _ in b.calls if dst == 0x4da860] ==
                 ([scenes[i]] if i in scenes else []), ('scene', outer, i))


def saves_and_network(b):
    origins = set()
    for mode in range(7):
        for status in range(5):
            b.put(0x7e11a8, '4H', mode, status, 99, 1)
            b.run('save', 0x4d9d50, args=(2,))
            b.expect_request(save_exit(mode, status))
            ui = [] if mode == 4 else [0x4d8620 if mode in (2, 3) else 0x4d7e80]
            need([dst for _, dst, *_ in b.calls if dst in (0x4d8620, 0x4d7e80)] == ui, 'save UI')
            origins.update(pc for pc, dest, *_ in b.calls if dest == 0x439e30)
            expected = 1 if status == 3 else 0 if (mode, status) == (6, 0) else 99
            need(b.read(0x7e11ac) == expected, ('save flags', mode, status))
    need(len(origins) == 7, 'save/load branch coverage')
    for stage in (2, 3, 4):
        b.put(TASK+0x1a50, 'I', stage)
        b.run('network', 0x444330, args=(0,))
        b.expect_request(16 if stage == 4 else 1)
    for stage, mode in ((9, 0), (10, 0), (4, 1)):
        for result in range(3):
            b.put(TASK+0x1a50, 'I', stage)
            b.run('network', 0x444330, args=(mode,), results={0x4478e0: result}, stop=0x4444e9)
            need(b.read(TASK+0x1a50) == (6, 11, 3)[result], 'network stage')
            need([d for _, d, *_ in b.calls if d in (0x444960, 0x4478e0)] ==
                 ([0x444960] if stage == 9 else []) + [0x4478e0], 'network transition')


def options(b):
    b.put(INPUT+0x199c, 'I', 1)
    b.put(INPUT+0x198c, 'I', 1)
    live = {0x44d9d0, 0x44d5b0, 0x4e2d00, 0x4e2da0, 0x4e2e00, 0x4e2e60, 0x4e2ec0, 0x4e2ef0, 0x4e2f20}
    for index in range(10):
        b.put(TASK+0x48, '3i', -1, -1, -1)
        for channel in range(3):
            x, y, _, _ = rectangles(b.image, 0x6067b8+80*channel, 10)[index]
            b.put(INPUT+0x196c, 'ii', x+313, y+300)
            need(b.run('volume', 0x44dad0, live=live) == 0, 'option in progress')
            need(b.read(TASK+0x48+4*channel) == index, ('option', index, channel))
            table = 0x738c40 if channel == 1 else 0x738c18
            need([v for _, d, v, _ in b.calls if d in (0x41da10, 0x40d6c0)] ==
                 [b.read(table+4*index)], 'preview')
        b.put(INPUT+0x196c, 'ii', 500, 440)
        need(b.run('volume', 0x44dad0, live=live) == 1, 'option confirmation')
        need([b.read(0x80933c+4*i) for i in range(3)] == [index]*3, 'volume fields')
        need([v for _, d, v, _ in b.calls if d in (0x41da10, 0x40d6c0)] ==
             [b.read(table+4*index) for table in (0x738c18, 0x738c40, 0x738c68)], 'applied volume')
    for length, field, value in [(39, 0, 0), (41, 0, 0)] + [
            (40, i, n) for i in range(3) for n in (-1, 0, 9, 10)]:
        b.length = length
        b.put(TASK+0x1c, '3i', 0, 0, 0)
        b.put(TASK+0x1c+4*field, 'i', value)
        pointer = b.run('option_read', 0x4e2f50, results={0x42a8e0: 1, 0x42ae70: TASK})
        need(pointer == (TASK if length == 40 and 0 <= value <= 9 else 0), 'read validation')
    b.run('option_exit', 0x44d560, args=(0,), live=live | {0x44d730, 0x44d610, 0x44d810, 0x44dad0,
          0x4e3070, 0x56cec0}, results={0x410a60: 1, 0x4db270: 1})
    b.expect_request(1)
    need([d for _, d, *_ in b.calls if d in (0x439e30, 0x42aec0)] == [0x439e30, 0x42aec0], 'option order')


def battles(b):
    # First apply the original selector 16. Inject one tick at the fade boundary.
    for scene in (45, 82):
        for result in range(6):
            b.put(TASK+0x38, 'I', 16)
            b.put(TASK+0x174, 'I', result)
            b.put(0x7f4488, 'h', scene)
            b.put(0x5ff720, 'i', -1)
            b.put(0x7a4184, 'h', 254)
            b.run('result_stage', 0x453f10, results={0x415040: 1})
            modes = [result+1] if result else []
            if scene == 45 and result in (4, 5):
                modes.append(12)
            need([arg for _, dst, arg, _ in b.calls if dst == 0x4998b0] == modes, 'result mode')
            need(b.read(0x5ff720, 'i') == (-1, 0, 1, 1, 2, 2)[result], 'result flag')

    def exit_case(scene, expected, *, next_id=0, network=0, slot=0, flag=-1, result=0,
                  abort=0, state=1, gate=1, halt=0):
        b.put(TASK+0x31, 'B', abort)
        b.put(TASK+0x174, 'I', result)
        b.put(TASK+0x2e884, 'I', gate)
        b.put(TASK+0x80ed4, 'I', TASK+0xf000)
        b.put(TASK+0xf00f, 'B', state)
        b.put(0x7f4488, 'hhBB', scene, next_id, 0, 1)
        b.put(0x7f4491, 'B', network)
        b.put(0x7f4504, 'B', slot)
        b.put(0x7f450c, 'B', 1)
        b.put(0x5ff720, 'i', flag)
        b.u.mem_write(0x8093f8, bytes(0x29a))
        b.u.mem_write(TASK+0xd0dbc, bytes(range(0xb0)))
        b.run('battle_exit', 0x451798, stop=0x451990, results={0x430f60: halt},
              live={0x4536c0, 0x456b20, 0x4daae0, 0x453890, 0x4dab50, 0x4dae70, 0x4da8a0, 0x4da8e0, 0x56cec0})
        b.expect_request(expected)
        if expected == 16:
            copied = bytearray(range(0xb0))
            copied[0x9d:0xa4] = bytes([0, 0, 2, 0, 0, 0, 0])
            need(b.read(0x7f4488, 'h') == next_id and b.read(0x7f448c, 'H') == 0x101
                 and b.read(0x7f4491, 'B') == network and b.u.mem_read(0x7f4518, 0xb0) == copied,
                 'handoff copy')
        if network and expected == 11:
            need([arg for _, dst, arg, _ in b.calls if dst == 0x473dc0] == [int(next_id != 0)], 'result arg')
    for scene in range(75, 84):
        for flag in (-1, 0, 1, 2):
            want = {76: 17, 77: 17, 78: 1, 79: 17, 80: 1, 82: 2 if flag == -1 else 17}.get(scene, 11)
            exit_case(scene, want, flag=flag)
        exit_case(scene, 1, abort=1)
    for result in range(6):
        exit_case(45, 1 if result in (4, 5) else 11, result=result)
    exit_case(45, 15, network=1, result=5)
    exit_case(45, 11, network=1, slot=1, result=5)
    exit_case(14, 16, next_id=15)
    exit_case(14, 11, next_id=15, state=2)
    exit_case(14, 11, next_id=15, gate=0)
    exit_case(16, 11, next_id=-1)
    exit_case(37, 16, next_id=38, network=1, slot=1)
    exit_case(37, 11, next_id=38, network=1, slot=1, halt=1)
    exit_case(37, 16, next_id=38, network=1, slot=0, halt=1)
    exit_case(40, 11, next_id=-1, network=1, slot=1)


def scoring(b):
    weights = (0, 10, 7, 5, 1, 0)
    for i, x in enumerate(weights):
        for j, y in enumerate(weights):
            b.u.mem_write(0x8093f8, bytes(0x29a))
            b.put(0x7f448d, 'B', 1)
            for n in (i, j):
                b.put(0x7f450c, 'B', n)
                b.put(0x7f45c0, 'hhhb', 18000, 42, 128, 71)
                b.put(0x7f4510, 'hh', n, 15)
                b.put(0x7f44be, 'B', 1 << n)
                b.run('accumulate', 0x4dab50)
            b.run('average', 0x4dae70, live={0x56cec0})
            need(b.read(0x8093f8, 'H') == 2 and b.read(0x80968a, 'h') == x+y, 'chain sum')
            rank = 1 + sum((x+y)//2 < cut for cut in (10, 7, 5, 1))
            need(b.read(0x7f450c, 'B') == rank and b.read(0x7f44be, 'B') == (1 << i | 1 << j)
                 and b.read(0x7f4510, 'h') == max(i, j) and b.read(0x7f4512, 'h') == 30
                 and b.u.mem_read(0x7f45c0, 7) == pack('<hhhb', 32767, 84, 256, 127), (i, j, rank))


def other_tasks(b):
    for flag in (-1, 0, 1, 2):
        b.put(0x5ff720, 'i', flag)
        b.put(TASK+0x30, 'I', 0)
        b.put(INPUT+0x1990, 'I', 1)
        b.run('coming', 0x42ff40, live={0x4300c0}, results={0x4db270: 1})
        b.expect_request(1)
        need(b.read(TASK+0x38) == 1+(flag != 0) and b.read(TASK+0x34) == 0, 'Coming')
    b.run('unused', 0x4598c0, results={0x459a00: 1})
    b.expect_request(10)
    b.run('unused', 0x5060b0)
    need(not b.calls, 'HataTask')
    b.run('unused', 0x45a6a9, stop=0x45a703)
    need([(x, y) for _, d, x, y in b.calls if d == 0x4079c0] ==
         [(v, v) for v in range(100, 300, 2)] and b.calls[-1][1] == 0x422360, 'TestTask')
    for demo, stage, off, trigger, start in ((True, 17, 0x32, 0x459e, 0x4e4028),
                                             (False, 4, 0x31, 0x5d00, 0x4fb51a)):
        for before in (trigger-2, trigger-1, trigger):
            b.put(FRAME-12, 'I', before)
            b.put(TASK+off, 'B', stage)
            b.run('media', start, stop=0x4e6c49 if demo else 0x4fc08f)
            need(b.read(TASK+off, 'B') == (100 if before+1 == trigger else stage), 'media tick')
        b.put(TASK+off, 'B', 100)
        b.run('media', start, stop=0x4e3b78 if demo else 0x4fc12d)
        b.expect_request(None if demo else 9)
    for mask in (0, 0x4000, 0x8000):
        b.put(INPUT+0x1950, 'I', mask)
        b.run('media', 0x4e6c49, stop=0x4e6cea if mask == 0x8000 else 0x4e3c3d)
        need(b.read(CTRL+0x8e0) == int(mask == 0x8000), 'demo exit')


def run():
    root = Path(__file__).resolve().parents[1]
    b = Branches((root/'analysis/hermit_game.exe').read_bytes())
    for group in (dispatcher, titles, saves_and_network, options, battles, scoring, other_tasks):
        group(b)
    need(b.cover == dict(dispatch=29, return_field=8, hit=156, title=30, save=35, network=12,
                         volume=40, option_read=14, option_exit=1, result_stage=12, battle_exit=61,
                         accumulate=72, average=36, coming=4, unused=3, media=11), 'fixture counts')
    return dict(b.cover)


if __name__ == '__main__':
    report = run()
    print(sum(report.values()), report)
