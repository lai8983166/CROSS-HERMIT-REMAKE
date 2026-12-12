"""Isolated x86 checks for mechanism_gap7.py. No OS, graphics or command stubs.

Synthetic map, positions, queue nodes and phase inputs are deliberately small.
The original functions build the records, lists, command payloads and links.
Run .venv-audit/Scripts/python.exe -B devtools/mechanism_gap7_probes.py.
"""
from collections import Counter
from hashlib import sha256
import json
from struct import pack, unpack_from

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

if __package__:
    from .game_mechanisms import commands as scan_commands, segments
    from .mechanism_probes import CTRL, EXPECTED, RECORD, RETURN, ROOT, STACK, need
    from .mechanism_gap7 import _catalog, _delay, _mask, _peers
else:
    from game_mechanisms import commands as scan_commands, segments
    from mechanism_probes import CTRL, EXPECTED, RECORD, RETURN, ROOT, STACK, need
    from mechanism_gap7 import _catalog, _delay, _mask, _peers


def work(n):
    return CTRL + 0x80aec + n*0x520


def record(n):
    return CTRL + 0xd0c2c + n*0xb0


def run():
    image = (ROOT/'analysis/hermit_game.exe').read_bytes()
    need(sha256(image).hexdigest() == EXPECTED, 'original image')
    uc = Uc(UC_ARCH_X86, UC_MODE_32)
    uc.mem_map(0x400000, (len(image)+4095) & ~4095)
    uc.mem_write(0x400000, image)
    uc.mem_map(CTRL, 0x400000)
    totals = Counter()

    def write(addr, fmt, *values):
        uc.mem_write(addr, pack('<'+fmt, *values))

    def read(addr, fmt='I'):
        return unpack_from('<'+fmt, uc.mem_read(addr, 4))[0]

    def call(pc, *args):
        write(STACK, 'I'*(len(args)+1), RETURN, *args)
        uc.reg_write(UC_X86_REG_ESP, STACK)
        uc.reg_write(UC_X86_REG_ECX, CTRL)
        uc.emu_start(pc, RETURN, count=500000)
        need(uc.reg_read(UC_X86_REG_EIP) == RETURN, f'incomplete {pc:X}')
        return uc.reg_read(UC_X86_REG_EAX)

    def unit(n):
        w = work(n)
        write(w, 'HH', 1, n)
        write(w+0x44, 'I', RECORD+0xf000)
        write(w+0x258, 'I', record(n))
        write(w+0x4f8, 'hhh', -1, -1, -1)
        return w

    def position(n, x, y):
        write(work(n)+0x2ec, 'II', (x*32+16)<<16, (y*16+8)<<16)

    def load(scene, roster):
        uc.mem_write(work(0), bytes(250*0x520))
        write(0x7f4488, 'H', scene)
        for r in roster:
            w, rec = unit(r.slot), record(r.slot)
            call(0x4da450, r.address, rec)
            need((read(rec+2, 'H'), read(rec+12, 'H'), read(rec+15, 'B'), read(rec+0xa4, 'B'),
                  *uc.mem_read(rec+0x96, 3)) ==
                 (r.role, r.job, r.state, r.side, r.kind, r.limit, r.group), f'record {r.address:X}')
            call(0x474fb0, w)
            call(0x4750b0, w)
            if r.side >= 4:
                need(read(w+0x2cc) == r.interval and not read(w+0x2e0), 'AI copy')
            position(r.slot, read(rec+0x9b, 'B'), read(rec+0x9c, 'B'))
        call(0x46e730)

    # Static tables include aliased scene numbers only once per (base, size).
    catalog = _catalog(image)
    for scenes, roster in catalog:
        targets = [r for r in roster if r.kind == 2 or r.interval]
        if not targets:
            continue
        load(scenes[0], roster)
        for r in targets:
            w = work(r.slot)
            active, waiting, quota = _peers(r, roster)
            need((call(0x480540, w), call(0x480640, w), call(0x480740, w)) ==
                 (len(active), len(waiting), quota), f'quota {r.address:X}')
            write(w+0x2e0, 'I', max(0, r.interval-1))
            need(call(0x480480, w) == bool(r.interval and quota) and not read(w+0x2e0),
                 f'interval {r.address:X}')
            totals['quota_templates'] += 1
            totals['quota_refs'] += len(scenes)
            totals['interval_and_quota'] += bool(r.interval and quota)
            totals['active_interval_and_quota'] += bool(r.state == 1 and r.interval and quota)

    # 133 has the misleading legacy label TACTENEMYEXITGROUP. Its second
    # operand is an immediate parameter index in all observed instructions.
    scripts = ROOT/'CROSS HERMIT/CROSS HERMIT/DATA/TACTICS/SCRIPT'
    keys = Counter()
    for path in scripts.glob('*.BIN'):
        data = path.read_bytes()
        for _, _, a, b in segments(data):
            for pos, op, size in scan_commands(data, a, b):
                if op in (132, 133):
                    need(op == 133 and size == 24, ('AI instruction', path, pos))
                    key = unpack_from('<I', data, pos+8)[0]
                    need(key >> 28 == 2, ('dynamic parameter', path, pos))
                    keys[key & 0xfffffff] += 1
    need(keys == {1: 29, 2: 39, 3: 32, 8: 10, 10: 10, 15: 10, 19: 10, 22: 10}, 'AI keys')
    totals['op133_rows'] = sum(keys.values())
    scene17 = next(rows for scenes, rows in catalog if 17 in scenes)
    load(17, scene17)
    data = (scripts/'T0017.BIN').read_bytes()
    write(0x7a49f4, 'I', CTRL-0x190)
    uc.mem_write(RECORD+0x10000, data)
    for pos in (0xb44, 0xb5c, 0xb74):
        need(unpack_from('<HH', data, pos) == (133, 24), 'T0017 sub21')
        call(0x42e6c0, 0, RECORD+0x10000+pos, 24)
    for r in scene17:
        rec, w = record(r.slot), work(r.slot)
        need(read(rec+15, 'B') == r.state, 'no exit')
        if r.group == 5 and r.side >= 4:
            need((read(rec+0xa2, 'B'), read(rec+0xa0, 'B'), read(w+0x2ac, 'B')) == (5, 0, 1),
                 'T0017 group 5 AI')
            totals['scene17_group5'] += 1
    need(totals['scene17_group5'] == 7, 'scene 17 group size')

    # A 64x64 passable grid. The original placement routine reads five
    # candidate offsets and writes its own temporary exclusion list.
    grid = CTRL + 0x3d68
    tiles, occupancy, attrs = RECORD, RECORD+0x8000, RECORD+0xb000
    offsets, mask, pool = RECORD+0xc000, RECORD+0xd000, RECORD+0xe000
    write(grid+0x2659c, 'II', tiles, occupancy)
    write(tiles+4, 'HH', 64, 64)
    write(occupancy, 'I', occupancy+4)
    write(grid+0x8c, 'I', attrs)
    for movement in range(4):
        write(attrs+12+movement*16, 'I', 1)
    write(grid+0x263b8, 'I4xHH', offsets, 5, 1)
    for i, (x, y) in enumerate(((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1))):
        write(offsets+6*i, 'bbH', x, y, 2)
    write(grid+8+5*4, 'I', mask)
    area = _mask(ROOT)
    uc.mem_write(mask, area)

    def reset_queue():
        uc.mem_write(CTRL+0x1798, bytes(32))
        uc.mem_write(pool, bytes(192))
        write(CTRL+0x1798+0x1c, 'I', pool)
        for i in range(6):
            node = pool+32*i
            write(node+4, 'II', node+32 if i < 5 else 0, node+12)

    def queue():
        result = []
        node = read(CTRL+0x1798+0x10)
        while node:
            need(pool <= node < pool+192 and len(result) < 6, 'queue node')
            result.append(read(node+8))
            node = read(node+4)
        return result

    # Scene 20 group 6. Keep the actual template, AI data and group, with
    # only these six slots populated. Disable graphics via 465040's -1 gate.
    group = [r for scenes, roster in catalog if 20 in scenes for r in roster if r.group == 6]
    need([r.slot for r in group] == list(range(211, 205, -1)) and all(r.kind == 1 for r in group),
         'scene 20 group 6')
    load(20, group)
    actor = work(211)
    write(RECORD+0xf048, 'h', -1)
    reset_queue()
    call(0x476470, actor)
    need(read(actor+0x292, 'B') == 19, 'scene 20 strategy')
    for i in range(300):
        call(0x475700, actor)
        write(actor+10, 'H', read(actor+10, 'H')+1)  # advance the 46B760 action count
        need(read(actor+0x290, 'B') == 19 and read(actor+0x292, 'B') == (24 if i == 299 else 0)
             and read(actor+0x2e0) == (i+1) % 300, ('mode 19', i))
    call(0x475700, actor)
    need(read(actor+0x290, 'B') == 24 and read(actor+12, 'H') == 180, 'prepare')
    for i in range(180):
        call(0x475700, actor)
        need(read(actor+12, 'H') == 179-i and not queue(), ('preparation', i))
    call(0x475700, actor)
    need(read(actor+0x293, 'B') == 2 and not queue(), 'animation gate')
    write(actor+4, 'B', 1)
    call(0x475700, actor)
    commands = queue()
    need([tuple(uc.mem_read(p, 3)) for p in commands] == [(4, n, n) for n in range(210, 205, -1)],
         'type 4 payloads in linked-list order')
    need(len({bytes(uc.mem_read(p+3, 2)) for p in commands}) == 5 and read(grid+0x263c8) == 5,
         'five distinct cells')
    need(all(read(record(n)+15, 'B') == 0 for n in range(206, 211)), 'queued only')
    for p in commands:
        n, x, y = uc.mem_read(p+2, 3)
        need(call(0x48e790, work(n), p) == 1 and read(record(n)+15, 'B') == 1 and
             read(work(n)+0x290, 'B') == 1 and read(work(n)+0x2ec) == (x*32+16)<<16 and
             read(work(n)+0x2f0) == (y*16+8)<<16, 'appear')
    call(0x46e730)
    need(call(0x480540, actor) == 0 and call(0x480640, actor) == 0, 'kind 1 is not counted')
    totals['scene20_appeared'] = len(commands)

    # Controlled release boundary. Restore the group and artificially fill
    # the last place with one kind-3 peer, leaving four eligible candidates.
    load(20, group)
    reset_queue()
    write(record(211)+0x97, 'B', 1)
    write(record(210)+0x96, 'B', 3)
    need(call(0x480740, actor) == 1, 'pre-release quota')
    write(record(210)+15, 'B', 1)
    call(0x46e730)
    need(call(0x480740, actor) == 0 and call(0x4807e0, actor, 10, 39, 5, 1) == 1 and
         len(queue()) == 1 and tuple(uc.mem_read(queue()[0], 3)) == (4, 206, 206), 'post-limit')
    totals['zero_quota_queued'] = len(queue())

    for effect in (0, 46, 47):
        for other in (0, 6):
            for view in (0, 1, 5, 9, 10, 25, 29, 32):
                write(record(211)+0x2c, 'B', view)
                write(actor+0x34, 'B', effect)
                write(actor+0x14, 'B', other)
                value = int(view*1.2) if effect == 46 else 32 if effect == 47 else view
                value = min(32, int(value*0.8) if other else value)
                need(call(0x4ddbb0, actor) & 255 == value, ('view', view, effect, other))
                totals['view_cases'] += 1

    for kind in (1, 2, 3):
        for lives in (0, 1, 2, 98, 99, 100, 255):
            rec = record(210)
            write(rec+15, 'B', 3)
            write(rec+0x96, 'BB', kind, lives)
            write(rec+0x14, 'HH2xHH2xII', 101, 0, 102, 0, 103, 0)
            call(0x479f40, work(210))
            regen = bool(kind == 3 and lives)
            need(read(rec+15, 'B') == (2 if regen else 4) and
                 read(rec+0x97, 'B') == lives-int(regen and lives < 99) and
                 (read(rec+0x16, 'H'), read(rec+0x1c, 'H'), read(rec+0x24)) ==
                 ((101, 102, 103) if regen else (0, 0, 0)), ('regeneration', kind, lives))
            totals['regeneration_cases'] += 1

    # All 13x13 offsets around a neutral point, including the rejected
    # perimeter. Give the voter role 387 to test the absence of a role gate.
    base, rec = work(0), record(0)

    def electorate(owner, sides, remaining):
        reset_queue()
        uc.mem_write(work(0), bytes(250*0x520))
        for n, side in enumerate([owner, *sides]):
            unit(n)
            write(record(n)+2, 'H', 393 if n == 0 else 387)
            write(record(n)+15, 'B', 1)
            write(record(n)+0xa4, 'B', side)
            position(n, 32, 32)
        write(base+0x290, 'B', 2)
        write(base+0x4fe, 'h', remaining)
        write(CTRL+0x108b34, 'B', 1)
        write(CTRL+0x108b48, 'B', 0)
        call(0x46e730)

    electorate(7, [5], 600)
    for mode in range(30):
        write(base+0x290, 'B', mode)
        need(call(0x4693b0, base) == (mode in (1, 12, 13, 25)), ('busy mode', mode))
        totals['busy_modes'] += 1
    for dx in range(-6, 7):
        for dy in range(-6, 7):
            position(1, 32+dx, 32+dy)
            inside = abs(dx) <= 5 and abs(dy) <= 5 and area[(dy+5)*11+dx+5]
            need(call(0x480d00, base) == (5 if inside else 0xffffffff), ('mask', dx, dy))
            totals['mask_positions'] += 1

    # Side counts are signed bytes. Overlaps in the large electorates
    # exercise the arithmetic only, with no claim about normal occupancy.
    for owner, votes, candidate, before, after, queued in (
        (7, [], -1, 300, 300, False),
        (7, [7, 0, 0, 2, 2], 2, 600, 0, True),
        (7, [4], 4, 600, 0, True),
        (0, [0, 5], -1, 899, 900, False),
        (0, [0, 5, 5], 5, 2, 1, False),
        (0, [5, 6], 6, 1, 0, True),
        (0, [4, 4, 5], 4, 1, 2, False),
        (0, [5], 5, 0, 0, False),
        (0, [], -1, 900, 900, False),
        (5, [], -1, 599, 600, False),
        (5, [], -1, 600, 600, False),
        (5, [0], 0, 1, 0, True),
        (7, [1]*127+[2], 1, 600, 0, True),
        (7, [1]*128+[2], 2, 600, 0, True),
    ):
        electorate(owner, votes, before)
        case = (owner, len(votes), candidate, before)
        need(call(0x480d00, base) == candidate & 0xffffffff, ('vote', case))
        need(call(0x480a60, base) == queued and read(base+0x4fe, 'h') == after and
             len(queue()) == int(queued) and read(rec+0xa4, 'B') == owner, ('hold', case))
        if queued:
            cmd, = queue()
            need(tuple(uc.mem_read(cmd, 3)) == (14, 0, 255) and read(cmd+6, 'H') == candidate,
                 ('capture payload', case))
            # Pre-existing command on the unit list suppresses queueing,
            # after the counter has reached zero.
            write(base+0x518, 'I', pool)
            write(base+0x4fe, 'h', before)
            need(call(0x480a60, base) == 0 and read(base+0x4fe, 'h') == 0 and
                 queue() == [cmd], 'duplicate capture')
            totals['duplicate_checks'] += 1
        totals['vote_cases'] += 1
    electorate(7, [5], 600)
    for opening, enabled in ((1, 1), (0, 0)):
        write(CTRL+0x108b48, 'B', opening)
        write(CTRL+0x108b34, 'B', enabled)
        need(call(0x480a60, base) == 0 and read(base+0x4fe, 'h') == 600 and not queue(), 'gate')
        totals['capture_gates'] += 1

    # Exercise the actual type-14 consumer and action table. The transition
    # count is supplied at threshold-1 and threshold, not inferred from FX.
    for role in range(387, 407):
        for target in (0, 5):
            electorate(7, [target], 600)
            write(rec+2, 'H', role)
            write(rec+0x9f, 'B', 1)
            need(call(0x480a60, base) == 1, 'neutral')
            cmd, = queue()
            write(base+7, 'B', 1)
            accepted = call(0x48ef60, base, cmd)
            need(accepted == (role >= 405), ('busy', role))
            if not accepted:
                need(read(base+0x292, 'B') == 0 and read(base+0x500, 'B') == 0, 'busy mutation')
                write(base+7, 'B', 0)
                need(call(0x48ef60, base, cmd) == 1, 'unblocked')
            need(read(base+0x292, 'B') == 21 and read(base+0x500, 'B') == target and
                 read(rec+0xa4, 'B') == 7, 'request, not writeback')
            call(0x475700, base)
            call(0x475700, base)
            need(read(base+0x293, 'B') == 2 and read(base+10, 'h') == 0, 'transition start')
            for offset in (-1, 0):
                write(base+10, 'h', _delay(role)+offset)
                call(0x475700, base)
                need(read(base+0x293, 'B') == 3+offset and read(rec+0xa4, 'B') == 7,
                     ('delay', role, offset))
            # Turn off voting to isolate the write before another call to 480A60.
            write(CTRL+0x108b34, 'B', 0)
            call(0x475700, base)
            need(read(rec+0xa4, 'B') == target and read(base+0x4fe, 'H') == (900 if target == 0 else 600)
                 and read(base+0x292, 'B') == (28 if role >= 405 else 2)
                 and read(rec+0x9f, 'B') == (1 if target == 0 else 2), ('writeback', role, target))
            totals['ownership_transitions'] += 1

    # 475700 runs 480A60 again after the mode 21 phase-3 write. If the
    # controlling side changed on the ground, the reset value can drop by one.
    electorate(7, [5], 0)
    write(base+0x290, 'BxxB', 21, 3)
    write(base+0x500, 'B', 0)
    call(0x475700, base)
    need(read(rec+0xa4, 'B') == 0 and read(base+0x4fe, 'H') == 899, 'same update vote')
    totals['after_same_update_vote'] = read(base+0x4fe, 'H')
    return totals


if __name__ == '__main__':
    print(json.dumps(run(), sort_keys=True))
