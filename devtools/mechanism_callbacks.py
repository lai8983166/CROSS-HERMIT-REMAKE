"""Original EXE only. Match callbacks to their construction sites and argument sources."""
from bisect import bisect_right
from collections import defaultdict
import gzip
from hashlib import sha256
import json
import re
from struct import pack, unpack_from


def _check(ok, source):
    if not ok:
        raise ValueError(f'callback evidence changed at {source}')


def _raw(image, pc, length):
    offset = pc - 0x400000
    return image[offset:offset+length]


def _word(image, pc):
    return unpack_from('<I', image, pc-0x400000)[0]


def _expect(image, pc, encoding):
    code = bytes.fromhex(encoding)
    _check(_raw(image, pc, len(code)) == code, f'{pc:X}')


def _edges(root, image):
    """Use v2 for function boundaries and call sites. Check displacements against the PE."""
    report = json.loads(gzip.decompress((root/'analysis/game-mechanisms-rea-v2.json.gz').read_bytes()))
    _check(sha256(image).hexdigest() == report['image'], 'v2 source')
    calls, incoming = defaultdict(list), defaultdict(list)
    for name, row in report['entries'].items():
        caller = int(name, 16)
        for site, target in row[4]:
            pc, dst = int(site, 16), int(target, 16)
            _check(_raw(image, pc, 1) == b'\xe8' and
                   (pc + 5 + _word(image, pc+1)) & 0xffffffff == dst, site)
            calls[caller].append((pc, dst))
            incoming[dst].append((pc, caller))
    return sorted(int(n, 16) for n in report['entries']), calls, incoming


def _vtable(image, exports, ctor):
    # MSVC emits mov dword ptr [eax/ecx/edx], imm32 after the base constructor.
    end = exports[bisect_right(exports, ctor)]
    writes = list(re.finditer(rb'\xc7[\x00-\x02](..[\x59-\x5c]\0)', _raw(image, ctor, end-ctor), re.S))
    _check(len(writes) == 1, f'{ctor:X} vptr')
    return int.from_bytes(writes[0][1], 'little')


def _tasks(root, image, exports, calls, incoming):
    requests = {_word(image, 0x49e4d3+4*i): i for i in range(25)}
    # 9 makes a second registration. The two load branches start before the YBC call.
    _check([requests[p] for p in (0x49e359, 0x49e3ee, 0x49e3f8, 0x49e413)] == [9, 20, 22, 24],
           '49E4D3')
    requests.update({0x49e35e: 9, 0x49e409: 22, 0x49e4aa: 24})
    _check((0x49e3ee, 0x49e880) in calls[0x49e2b0], 'request 20')
    rows = []
    for pc, factory in sorted(incoming[0x4216c0]):
        ctor, = [dst for site, dst in calls[factory] if site < pc and dst not in (0x428a40, 0x424f80)]
        _check(any(dst in (0x439ef0, 0x504d70) for _, dst in calls[ctor]), f'{ctor:X} base')
        table = _vtable(image, exports, ctor)
        work, release = _word(image, table), _word(image, table+4)
        _check(work in exports and release in exports, f'{table:X} slots')
        args = _raw(image, pc-20, 20)
        _check(args[:6:2] == bytes.fromhex('6a 6a 8b') and args[5] == 13 and
               args[10:] == bytes.fromhex('51 8b 0d 004a7a00 83c164'), f'{pc:X} args')
        slot = args[6:10]
        publish = b'\x89\x0d' + slot + b'\x8b\x15' + slot + bytes.fromhex('c6422801')
        _check(publish in _raw(image, factory, pc-factory), f'{factory:X} assignment')
        sources = []
        for site, caller in sorted(incoming[factory]):
            if caller == 0x49e2b0:
                sources.append(f'请求 {requests[site]}（{site:X}）')
            elif caller == 0x49e880:
                sources.append(f'请求 20 经 49E880（{site:X}）')
            else:
                sources.append(f'{caller:X}（{site:X}）')
        source = root/f'analysis/decomp_all/{factory:x}.c'
        name, = re.findall(rb'(\w+)\.cpp', source.read_bytes(), re.I)
        values = (factory, ctor, table, work, release, int.from_bytes(slot, 'little'))
        rows.append([*(f'{a:X}' for a in values), args[3], args[1],
                     '、'.join(sources) or '未见直接来调', name.decode('ascii')])
    _check(len(rows) == 26 and len({r[2] for r in rows}) == 23, '4216C0 registrations')
    _check({r[0] for r in rows if r[8] == '未见直接来调'} ==
           {'459650', '461690', '462E70', '4D1640', '4D1730', '505E80'}, 'unlinked factories')
    return rows


def task_rows(root, image):
    """Shared by the standalone probe. No disassembler or external dependencies."""
    return _tasks(root, image, *_edges(root, image))


def _indexed(image, exports):
    """Verify the null check and indirect CALL refer to the same array."""
    arrays = {}
    for site, sib, guard, guard_sib, base, length, count in (
        (0x49027b, 0x8d, 0x490252, 0x85, 0x618fb8, 70, 22),
        (0x490afb, 0x95, 0x490ada, 0x85, 0x6190d0, 70, 20),
        (0x4dfaf8, 0x85, 0x4dfad7, 0x8d, 0x738af8, 70, 11),
        (0x4dcf56, 0x8d, 0x4dcf3f, 0x8d, 0x738998, 86, 24),
    ):
        _check(_raw(image, site, 7) == pack('<BBBI', 0xff, 0x14, sib, base), f'{site:X}')
        _check(_raw(image, guard, 8) == pack('<BBBIB', 0x83, 0x3c, guard_sib, base, 0), f'{guard:X}')
        rows = {i: p for i in range(length) if (p := _word(image, base + 4*i))}
        _check(len(rows) == len(set(rows.values())) == count and all(v in exports for v in rows.values()),
               f'{base:X}')
        arrays[site] = rows
    _check(0x738998 + 86*4 == _word(image, 0x4de91c), '4DE8F0 default mode')
    return arrays


# Byte offsets in the 36-byte modifier block, then the field read or written in 4B93C0.
_USE = {
    0: '命中', 2: '威力', 4: '浮动', 6: '回避', 8: '战斗记录+4E', 10: '护甲',
    12: '战斗记录+4F', 14: '战斗记录+50', 16: 'HP上限', 18: 'HP回复间隔减项',
    20: 'MP回复间隔减项', 28: '战斗记录+2E', 30: 'MP上限', 32: 'ENGAGE',
}


def _skill_rows(image, calls, skills):
    """Decode the x87 add/multiply/divide operands and final modifier writes separately."""
    _expect(image, 0x4dcf6d, '66 8b 82 d02d6c00 66 89 45 f4')
    _expect(image, 0x4b9871, '03 42 20')
    _expect(image, 0x4b97f7, '0fbf4214 898568ffffff db8568ffffff dee9')
    _check(unpack_from('<f', image, 0x192770)[0] == 100, '592770')
    _check(set(skills) == {k for k in range(1, 100) if image[0x2c2dcd+72*k] == 3} ==
           {k for k in range(1, 100) if not any(_raw(image, 0x6d4e58+7*k, 7))}, 'skill modes')
    rows = []
    for i, fn in skills.items():
        attack = 0x6c2dc8 + 72*i
        init = bytes.fromhex('c745fc') + pack('<I', attack) + bytes.fromhex('6a246a008b450c50')
        (clear, dst), *rest = calls[fn]
        _check(dst == 0x56cec0 and _raw(image, clear-len(init), len(init)) == init, f'{fn:X} init')
        formulas, outputs = [], []
        start = clear + 5
        for pc, dst in rest:
            if dst == 0x56cfcc:
                # Word offsets in the attack row, byte offset in the character record.
                body = _raw(image, start, pc-start)
                base, *rate = [x[0] for x in re.findall(rb'\x0f\xbf[\x42\x48\x51](.)', body, re.S)]
                value = unpack_from('<h', image, attack+base-0x400000)[0]
                if i == 81:
                    _check(not rate and value == 18000, '4DCD70 duration')
                    formulas.append(str(value))
                else:
                    actor, = re.findall(rb'\x8a[\x42\x48\x51](.)', body, re.S)
                    pct, = rate
                    coeff = unpack_from('<h', image, attack+pct-0x400000)[0]
                    _check(body[-11:-9] == b'\xda\x4d' and body.endswith(bytes.fromhex('d83570275900dec1')),
                           f'{pc:X} x87')
                    expression = f'{value}{coeff:+d}%×角色[+{actor[0]:02X}]'
                    if _raw(image, pc+5, 3) == bytes.fromhex('6bc0ff'):
                        expression = f'−截断({expression})'
                    formulas.append(expression)
                start = pc+5
            elif dst == 0x4db650:
                _expect(image, pc-14, '68007d0000 680083ffff')
                write = _raw(image, pc+5, 10)
                _check(re.match(rb'\x83\xc4\x0c\x8b[\x4d\x55]\x0c\x66\x89[\x02\x41\x42]', write), f'{pc:X}')
                outputs.append(0 if write[8] == 2 else write[9])
        if i == 17:
            _check(bytes.fromhex('c745f800000000') in _raw(image, fn, 0xd0), '4DBC70')
            formulas.append('0')
        if i == 30:
            _check(bytes.fromhex('66c741120000') in _raw(image, fn, 0x40), '4DC2F0')
            formulas.insert(0, '0')
            outputs.insert(0, 0x12)
        if i == 81:
            _expect(image, 0x4dcdc8, '894120')
            outputs.append(0x20)
        if i == 83:
            _expect(image, 0x4dce9f, '66c740140083')
            outputs.append(0x14)
            formulas[-1] = '−32000（4DCE9F 覆盖计算结果）'
        _check(len(outputs) == len(formulas) and bool(outputs) == (i not in (1, 62, 84)), f'{fn:X}')
        detail = '，'.join(f'+{off:02X}={expr}' for off, expr in zip(outputs, formulas))
        rows.append([i, f'{fn:X}', f'{attack:X}', detail or '仅清零',
                     '、'.join(_USE[off] for off in outputs) or '无额外修正'])
    return rows


def _status_sources(image, calls, incoming):
    """Recover kind and condition arguments at direct calls, including the forwarding helper."""
    _expect(image, 0x48c90f, '8b5514 52 8b450c 50 8b4d10 51 8b551c 52 8b4dfc')
    _expect(image, 0x492157, '8a421a 50')
    _expect(image, 0x489927, '8a5145 52')
    _expect(image, 0x4dfbc0, '8a8896406f00')
    _expect(image, 0x4dfc04, '8a9408aa2d6b00')
    _expect(image, 0x4828fb, '8a4204 83f801 751a')
    _expect(image, 0x482908, '8a510c')
    _expect(image, 0x482922, '8a420a')
    _expect(image, 0x48296a, '8a4205 83f802 750d 8b4df0 3b4df4 7f05')
    _expect(image, 0x4829db, '666bc9ff 8b5514 66894a0e')
    _expect(image, 0x4829e9, '817808b8000000 7d17')
    _check((0x48c8c0, 0x4828a0) in calls[0x48c850] and (0x482955, 0x467e00) in calls[0x4828a0],
           'condition duration')
    _check(len(incoming[0x490180]) == 11 and len(incoming[0x48c850]) == 12, '490180 callers')
    sources = defaultdict(list)
    for dst in (0x490180, 0x48c850):
        for site, caller in incoming[dst]:
            if caller == 0x48c850:
                _check(site == 0x48c922, '48C850 forwarding')
                continue
            if site == 0x492d43:
                _expect(image, site-9, '6a00 6a07 6a41 8b4dfc')
                sources[7].append('492C20 经 48C850')
                continue
            args = _raw(image, site-11, 11)
            _check(re.fullmatch(rb'\x6a.\x6a.\x8b.[\x08\x10][\x50-\x52]\x8b\x4d\xfc', args, re.S),
                   f'{site:X} args')
            kind, i = (args[1], args[3]) if dst == 0x48c850 else (args[3], args[1])
            _check(kind == (0 if dst == 0x48c850 else 2), f'{site:X} kind')
            # Verify both tiers of the effect switch, then the CALL in that block.
            branch = _word(image, 0x48b621 + 4*image[0x8b681+i-2])
            _check((branch+0x17, caller) in calls[0x48b2e0], f'48B2E0 case {i}')
            sources[i].insert(0, f'{caller:X}' + (' 经 48C850' if kind == 0 else ' 直接'))
    effects = defaultdict(list)
    for i in range(1, 1025):
        row = 0x6c2dc8 + 72*i
        _check(_word(image, row) & 0xffff == i, f'{row:X}')
        effect = image[row+0x1a-0x400000]
        if effect:
            effects[effect].append(str(i))
    _check(len(sources) == 21 and set(sources)-{45} == set(effects) and
           sum(map(len, effects.values())) == 74, 'attack effects')
    return sources, effects


def _status_writes(image, exports, fn):
    """Recover destination, saturation ceiling, attack coefficients and unit byte."""
    code = _raw(image, fn, exports[bisect_right(exports, fn)]-fn)
    terms = re.findall(rb'\x0f\xbf\x42(.)\x03\xc8\x8b\x55\x0c\x8b\x82\x58\x02\0\0'
                       rb'\x33\xd2\x8a\x50(.)\x8b\xc2\x8b\x55\xfc\x0f\xbf\x52(.)'
                       rb'\x0f\xaf\xc2\x99\xbe\x64\0\0\0\xf7\xfe', code, re.S)
    writes = re.findall(rb'\xc7\x45\xf8(....)\x8b\x45\x10'
                        rb'(?:\x66\x8b\x4d\xf8\x66\x89(?:\x08|\x48(.))|\x8a\x4d\xf8\x88\x48(.))', code, re.S)
    _check(len(terms) == len(writes) > 0, f'{fn:X} status writes')
    results = []
    for (base, actor, pct), (limit, word, byte) in zip(terms, writes):
        offset = (word or byte or b'\0')[0]
        cap = int.from_bytes(limit, 'little')
        _check(cap == (100 if offset in (10, 12) else 255 if byte else 999), f'{fn:X} ceiling')
        results.append(f'+{offset:02X}≤{cap}（+{base[0]:X}/+{pct[0]:X}，单位+{actor[0]:X}）')
    return '、'.join(results)


def _status_rows(image, exports, calls, incoming, arrays):
    apply, tick, modify = (arrays[k] for k in (0x49027b, 0x490afb, 0x4dfaf8))
    sources, effects = _status_sources(image, calls, incoming)
    _check(set(apply)-{21} == set(sources) and set(apply)-{41, 44} == set(tick) and
           set(modify) <= set(apply), 'status domains')
    _check([_raw(image, pc-5, 2) for pc, _ in sorted(incoming[0x490a50])] ==
           [bytes((0x6a, i)) for i in range(3)], '490350 kinds')
    _check([_raw(image, pc-4, 4) for pc, _ in sorted(incoming[0x4dfa70])] ==
           [bytes((0x83, 0xc2, i, 0x52)) for i in (0x14, 0x24, 0x34)], '4DEA30 slots')
    _expect(image, 0x495150, '83c014')
    _expect(image, 0x4951f6, '83c014 8b4df8 884101')
    _check((0x49515b, 0x4951b0) in calls[0x495130] and (0x495206, 0x495630) in calls[0x4951b0],
           'effect queue')
    _expect(image, 0x493375, 'c6410100')
    _expect(image, 0x4931d5, 'c6410101')
    _expect(image, 0x493076, '899110050000')
    _check((0x46b7f5, 0x490350) in calls[0x46b760] and (0x46b884, 0x493450) in calls[0x46b760]
           and all(any(dst == 0x493020 for _, dst in calls[src]) for src in (0x493320, 0x493180))
           and [dst for _, dst in calls[0x493450]].count(0x472550) == 3, 'unit effect queue')
    rows = []
    for i, fn in apply.items():
        _expect(image, fn+24, f'8b450c c600{i:02x}')
        event = 10 if i < 41 else 14
        _check([dst for _, dst in calls[fn] if dst != 0x56ce80] ==
               ([] if i == 21 else [0x46beb0]) + [0x495130], f'{fn:X} application')
        evt_site, = [pc for pc, dst in calls[fn] if dst == 0x495130]
        _expect(image, evt_site-9, f'6a{event:02x}')
        update = '无'
        if i in tick:
            t = tick[i]
            if i == 13:
                _expect(image, t+24, '5f5e5b 8be5 5d c3')
                update = f'{t:X} 空函数'
            else:
                _expect(image, t+24, '8b450c 668b480c 6683c101 8b550c 66894a0c '
                                     '8b450c 0fbf480c 81f9b4000000')
                extra = [dst for _, dst in calls[t] if dst != 0x56ce80]
                _check(extra == ([0x493320] if i in (4, 9) else [0x493180] if i in (5, 10) else []),
                       f'{t:X} tick')
                event_kind = {0x493320: 'HP', 0x493180: 'MP'}
                update = f'{t:X} ' + (f'归零并调 {extra[0]:X} 将 {event_kind[extra[0]]} 变化入队'
                                     if extra else '仅计数归零')
        formula = '无'
        if i in modify:
            formula = f'{modify[i]:X} ' + _status_writes(image, exports, modify[i])
        source = '、'.join(sources.get(i, [])) or '未见实参'
        if i < 21:
            status = _raw(image, 0x6f4088+16*i, 16)
            _check(status[4] in (1, 2) and status[5] == 1 and status[14] == 0, f'status {i} gates')
            source += '，4828A0 取目标快照' + ('+0C' if status[4] == 1 else '+0A')
        rows.append([i, '、'.join(effects.get(i, [])) or '未见', source,
                     '—' if i == 21 else 0 if i < 41 else 2,
                     f'{fn:X} 参数 {event}→记录 {event+40}', update, formula])
    return rows


def callback_tables(root, image):
    exports, calls, incoming = _edges(root, image)
    tasks = _tasks(root, image, exports, calls, incoming)
    arrays = _indexed(image, exports)
    skills = _skill_rows(image, calls, arrays[0x4dcf56])
    statuses = _status_rows(image, exports, calls, incoming, arrays)
    return [
        ['任务登记', '登记函数 构造函数 虚表 工作体 析构 全局指针 链号 参数 上游 源文件名', tasks, [6, 7, 8],
         '4216C0 的 26 处直接调用。工作体与析构取构造完成时虚表的前两项。'
         '请求号来自 49E4D3，9 依次登记两项。上游仅列直接调用及请求 20 的中转，未验证所有请求均能触发。'],
        ['技能修正', '技能号 回调 攻击行 修正区写入 4B93C0对应项', skills, [],
         '在 1–99 中，攻击行 +5 等于 3、七字节模式全零与 738998 的 24 项非空槽恰好同组。'
         '角色取无符号字节，行常量和比例取有符号短字。先算和再向零截断，普通短字限 ±32000。'
         '列出回调写入，不含 4DCF00 随后回填的 +18。+20 是 32 位 ENGAGE 增量。回复间隔会减去对应修正。'],
        ['状态来源', '状态号 攻击行号 施加来源 槽 施加回调 周期回调 数值回调与上限', statuses, [3],
         '扫描 6C2DC8 起连续编号 1–1024 的 +1A，列出 74 个非零值。49215E 传该值，另四处取战斗记录 +45。'
         '槽 0 的 11 项按状态行 +4 选目标字段，缩放后时长至少为 184。'
         '495130 与 4951B0 各加 20，有空位才写记录。周期计数 +C 达 180 归零。'
         '数值列是快照偏移和上限，下限 0。括号内依次为状态 +4 指定攻击行中的常量和比例偏移、单位 +258 所指记录的属性偏移。'
         '修正量为常量加属性乘比例除以 100，除法向零截断。'],
    ]


def callbacks(root, image, sites):
    """Static choices for the original call sites, not a claim of natural execution."""
    exports, calls, incoming = _edges(root, image)
    tasks = _tasks(root, image, exports, calls, incoming)
    arrays = _indexed(image, exports)
    for pc, enc in (
        (0x421751, '8b5510 895118'), (0x421eca, '68501f4200'),
        (0x421f7c, '8b4818 51 8b55fc 8b02 8b4dfc ff10'),
        (0x421ba1, '8a5128 85d2 7426 8b4508 8b10 8bf4 8b4d08 ff5204'),
        (0x422204, '8a4828 85c9 7426 8b5508 8b02 8bf4 8b4d08 ff5004'),
        (0x4bd6b0, '8b45fc 8b10 8bf4 8b4dfc ff5204'), (0x4bd6c4, '6a0a'),
        (0x4d1af2, '837df0ff 7402 eb02 eb14 a1040f7e00 50'),
        (0x4d1b10, '8b4dfc 8b11 8bf4 8b4dfc ff5204'),
        (0x424a13, '8b4dfc 8b11 8b4dfc ff12'),
        (0x424bb3, '8b4dfc 8b11 8b4dfc ff5204'),
        (0x424d5c, '8b45fc 8b10 8b4dfc ff5208'),
        (0x4503ed, '80494200'), (0x4592ac, '8b45f0 50 6880494200'),
    ):
        _expect(image, pc, enc)
    base = _vtable(image, exports, 0x422290)
    _check(base == 0x594a54 == _vtable(image, exports, 0x4222d0), 'task base')
    for chain in ((0x4bd620, 0x4bd590, 0x439f80, 0x4222d0), (0x4d1a40, 0x4d1960, 0x439f80),
                  (0x504d70, 0x439ef0, 0x422290), (0x4d1960, 0x4d19e0, 0x4cdd00)):
        for src, dst in zip(chain, chain[1:]):
            _check(any(target == dst for _, target in calls[src]), f'{src:X}→{dst:X}')
    # Include the base task and installed derived tables. Intermediate vptrs
    # during construction and teardown are not separate task registrations.
    task_tables = {int(r[2], 16) for r in tasks} | {base}
    windows = {_vtable(image, exports, fn) for fn in (0x424670, 0x44fbb0, 0x459300)}
    _check(windows == {0x594aa8, 0x5986a0, 0x59a7c0}, 'CPP_CLASS')
    result = {}

    def add(site, category, targets, description):
        choices = sorted(set(targets))
        _check(site in sites and choices and all(a in exports for a in choices), f'{site:X}')
        result[site] = (category, choices, description)

    add(0x49027b, '状态施加', arrays[0x49027b].values(),
        '490180 经冲突、优先级和 4902E0 清槽后查 618FB8。22 个非空槽。'
        '48B2E0 的实参覆盖其中 21 个，缺状态 21。状态 45 有 48C3D0 分支，攻击行 +1A 未见 45。')
    add(0x490afb, '状态周期', arrays[0x490afb].values(),
        '490350 依次更新槽 0、1、2。490A50 中时长 1 减至 0 先清槽，初值 0 可继续查 6190D0。'
        '13 为空函数。计数达 180 时 4/9 经 493320、5/10 经 493180 把 +E 的有符号值分别压入 HP、MP 变化链。'
        '493020 插在单位 +510 链首，46B884 再调 493450 依次交给 472550。')
    add(0x4dfaf8, '状态数值', arrays[0x4dfaf8].values(),
        '4DEAA0 先调 4DE930，再经 4DEA30 处理 +14、+24、+34。4DFA70 要求类型和时长均非零，'
        '738AF8 有 11 个数值回调。41、44 有数值修正而无周期回调。')
    add(0x4dcf56, '技能修正', arrays[0x4dcf56].values(),
        '4DB340 累加角色 +52 的八个技能，4DCF00 查 738998，随后以攻击行 +8 回填修正区 +18。'
        '按相邻 738AF0 截至槽 85，未见函数内同等上界检查。24 项非空，1、62、84 仅清零。')
    add(0x421f88, '任务执行', (_word(image, t) for t in task_tables),
        '4216C0 登记到链表并存参数 +18，421EA0 交给 421F50 从虚表首项启动。'
        '26 个登记函数对应 23 张派生表，另列 594A54 的空回调 422330。六个登记函数未见直接来调。')
    for site, mode in ((0x421bb2, '421850 等待任务结束'), (0x422215, '422090 强制结束线程')):
        add(site, '任务释放', (_word(image, t+4) for t in task_tables),
            mode + '，421D50 摘链。对象 +28 非零才调虚表 +4 后由 428AD0 释放。'
            '列出登记虚表与基类候选，战果和 YBC 可先自行析构，恢复 594A54 后此处仅调 422300。')
    add(0x4bd6ba, '战果收尾', [_word(image, 0x5a0dfc+4)],
        '请求 11 经 4BD6F0 和 4BD540 安装 5A0DFC。4BD660 先调 422360，再经虚表 +4 调 4BD620，'
        '4BD590 中的 4DB120 停背景乐。返回后 4BD6CF 调 439E30 请求 10。')
    add(0x4d1b1a, '脚本收尾', [_word(image, 0x5c306c+4)],
        '4D1910 安装 5C306C。4D1A80 循环调用 4CE8F0 与 422360，退出经 4D0750，'
        '7E0F04 不为 −1 时先请求后继，再由虚表 +4 调 4D1A40，经 4D1960 清理脚本对象。')
    for site, offset, note in (
        (0x424a1b, 0, '424980 取首项。主窗口 44FC54 安装 5986A0，450D30 调 4272E0。'
                      '4591E0 虽构造 59A7C0 对话对象，4592AC 传入原 this，未证实调到 459350。'),
        (0x424bbb, 4, '424B20 取 +4，三表均为 424C30，转旧过程或默认框架过程。'),
        (0x424d64, 8, '424CC0 取 +8，三表均为 424DE0，转旧过程或默认子窗口过程。'),
    ):
        add(site, '窗口分派', (_word(image, t+offset) for t in windows),
            '424730 绑定 CPP_CLASS。仅列 594AA8、5986A0、59A7C0 的候选。' + note)
    return result
