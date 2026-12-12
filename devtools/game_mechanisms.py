"""Read-only inventory of the original dispatch tables and the remake's entry points.

Run python -B devtools/game_mechanisms.py [--check] from this checkout.
No game execution or resource extraction. The Markdown is the reviewed input.
"""
import argparse
import hashlib
import json
import re
import struct
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / 'CROSS HERMIT/CROSS HERMIT/DATA'
MD = ROOT / 'docs/game_mechanisms.md'
OUT = MD.with_suffix('.html')
IMAGE = (ROOT / 'analysis/hermit_game.exe').read_bytes()
SHA = '588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005'


def require(ok, note):
    if not ok:
        raise ValueError(str(note))


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    return (ROOT / path).read_text(encoding='utf8')


def load(path):
    return json.loads(read(path))


def numbers(data, pos, n, fmt='I'):
    return struct.unpack_from('<' + str(n) + fmt, data, pos)


def word(addr, fmt='I'):
    return numbers(IMAGE, addr - 0x400000, 1, fmt)[0]


def segments(data):
    # Both groups, unlike the group-0-only scope in school_retained_portrait_catalog.
    def package(pos, end):
        size, n = numbers(data, pos, 2)
        require(pos+size == end and 8+4*n <= size, ('package', pos, size, n))
        offsets = [pos+i for i in numbers(data, pos+8, n)] + [end]
        require(offsets == sorted(offsets) and offsets[0] >= pos+8+4*n, offsets)
        return list(zip(offsets, offsets[1:]))

    groups = package(0, len(data))
    require(len(groups) == 2, len(groups))
    for g, (begin, stop) in enumerate(groups):
        for i, (start, end) in enumerate(package(begin, stop)):
            if data[start:end] == b'dmf\0':
                continue
            yield g, i, start, end


def commands(data, start, end):
    n = numbers(data, start, 1)[0]
    require(n in (3, 4), (start, n))
    a, b, *others = numbers(data, start+4, n)
    # YSTEXT stores its final two pool pointers in reverse order.
    require(4+4*n <= a <= b <= min(others) and max(others) <= end-start, (start, a, b, others))
    at = start+a
    while at < start+b:
        op, step = numbers(data, at, 2, 'H')
        require(step >= 4 and step % 2 == 0 and at+step <= start+b, (start, at, op, step, start+b))
        yield at, op, step
        at += step


def script_tables():
    chapters = load('prototype/data/school_ybc_chapters.json')['chapters']
    script_files = sorted(p for p in DATA.rglob('*.YBC') if p.parent.name != 'BIG5')
    script_files += sorted((DATA/'TACTICS/SCRIPT').glob('*.BIN'))
    require(len(set(p.name for p in script_files)) == len(script_files), 'ambiguous script name')
    require({p.name for p in DATA.rglob('BIG5/*.YBC')} <= {p.name for p in script_files}, 'extra YBC')
    counts, samples = defaultdict(Counter), {}
    files, subs = [], []
    old = Counter()
    hashes = hashlib.sha256()
    for p in script_files:
        data = p.read_bytes()
        mirror = p.parent/'BIG5'/p.name
        if mirror.exists():
            require(mirror.read_bytes() == data, p.name)
        hashes.update(p.name.encode() + bytes.fromhex(sha(data)))
        tactic = p.suffix == '.BIN'
        label = '战术' if tactic else p.relative_to(DATA).parts[0]
        key = p.stem[7:] if p.stem.startswith('CHAPTER') else ''
        kind = '章节' if key else label
        rows, tails, which = [], [], []
        for g, i, start, end in (segments(data) if tactic else [(None, 0, 0, len(data))]):
            part = '组'+str(g) if tactic else kind
            seq = list(commands(data, start, end))
            ops = [r[1] for r in seq]
            stop = ops.index(19)+1 if 19 in ops else 0
            tail = '无 END' if not stop else ('END 后 '+str(len(seq)-stop) if stop < len(seq) else '')
            if tail:
                tails.append(f'{g}/{i} {tail}' if tactic else tail)
            if key:
                entry = chapters[key]
                require(entry['sha256'] == sha(data) and [r[:2] for r in entry['rows']] ==
                        [[a, b] for a, b, _ in seq], p.name)
            if tactic:
                subs.append([p.stem, g, i, f'{start:X}', len(seq), tail or '末尾 END',
                             ' '.join(map(str, sorted(set(ops))))])
            for at, op, size in seq:
                counts[part][op] += 1
                samples.setdefault(op, f'{p.stem} +{at:X}')
                which.append(at)
            rows.extend(ops)
        export = ('script_disasm' if tactic else 'ybc_disasm' if mirror.exists() else 'ybc_disasm_jp')
        dump = read(f'analysis/{export}/{p.name}.txt')
        pcs = [int(m, 16) for m in re.findall(r'(?m)^([a-f0-9]+):[^\n]*?adv=', dump)]
        old[label, 'dump'] += len(pcs)
        old[label, 'outside'] += sum((Counter(pcs) - Counter(which)).values())
        old[label, 'omitted'] += sum((Counter(which) - Counter(pcs)).values())
        files.append([p.stem, kind, len(rows), len(pcs), '、'.join(tails) or ('末尾 END' if rows else '无代码'),
                      '目录逐行相符' if key else '调用路径另核', ' '.join(map(str, sorted(set(rows))))])
    require(hashes.hexdigest() in MD.read_text(encoding='utf8'), 'script sources changed')
    print('scripts', len(files), len(subs), {k: (v.total(), len(v)) for k, v in counts.items()},
          'old addresses', dict(old), 'fingerprint', hashes.hexdigest())
    require(len(files) == 262 and len(chapters) == sum(f[1]=='章节' for f in files) == 153, 'corpus')
    return files, subs, counts, samples


def vm_table(counts, samples):
    from capstone import Cs, CS_ARCH_X86, CS_MODE_32
    md = Cs(CS_ARCH_X86, CS_MODE_32)
    opmap = load('analysis/ybc32_opmap.json')
    gd = read('prototype/sim/school_ybc_player.gd').split('func advance(', 1)[1]
    cases = {}
    for ids, body in re.findall(r'(?m)^\t{3}([\d,]+):\n((?:\t{4}.*\n)+)', gd):
        for i in ids.split(','):
            cases[int(i)] = '跳过' if '\tpass' in body else '有分支'
    rows = []
    c = read('analysis/decomp_all/4ce8f0.c')
    by_case = {int(i, 0)+5: int(a, 16) for i, a in re.findall(
        r'case (0x\w+|\d+):\s+local_10 = FUN__text__00([0-9a-f]+)\(', c)}
    require(set(by_case) == set(map(int, opmap)), 'opmap vs decompiler')
    waits = wait_handlers(c)
    for op in range(173):
        name = ''
        if op < 150:
            p = word(0x624850 + 4*op) - 0x400000
            match = re.search(rb'CODE_(\w+)', IMAGE[p:p+80])
            if match:
                name = match[1].decode()
        handler, branch = '表外', ''
        if op >= 5:
            addr = word(0x4d03cf + (op-5)*4)
            branch = f'{addr:X}'
            calls = []
            for ins in md.disasm(IMAGE[addr-0x400000:addr-0x400000+128], addr):
                if ins.mnemonic == 'call' and ins.op_str.startswith('0x'):
                    calls.append(int(ins.op_str, 16))
                if ins.mnemonic in ('jmp','ret'):
                    break
            if op in by_case:
                target = by_case[op]
                require(target == int(opmap[str(op)][0], 16) and target in calls, op)
                handler = f'{target:X}'
            else:
                require(addr == 0x4cfeb0 and not calls, op)
                handler = '共用默认'
        if op == 19:
            handler, branch = '4CE090 / 4CE800', '4CEA19 特判'
        nums = [counts[k][op] for k in ('章节','ADV','ALLRESULT','YSTEXT','组0','组1')]
        rows.append([op, name, branch, handler, *nums, cases.get(op, '无分支'),
                     samples.get(op, '未见记录'), waits.get(op, '')])
    total = sum(counts.values(), Counter())
    require(set(total) <= set(range(173)) and set(counts['章节']) <= cases.keys(), 'new opcode')
    require(len(waits) == 30 and len(total) == 94, 'VM summary')
    print('VM', len(total), 'cases', len(cases), 'pass',
          sum(n for op, n in counts['章节'].items() if cases[op] == '跳过'),
          'only group1', sorted(counts['组1'].keys()-counts['组0'].keys()))
    return rows


def routes():
    # Keep template, scene, objective and terrain IDs separate (see m3_map_routes).
    def terrain(s):
        pos = word(0x6b13f0+16*s)-0x400000
        raw = IMAGE[pos:pos+10] if 0 <= pos < len(IMAGE) else b''
        return raw[:5].decode().upper() if re.fullmatch(rb'map\d\d\.bin\0', raw, re.I) else ''

    def next_scene(s):
        return word(0x6ad1d2+42*s, 'h')

    maps = {p.stem.upper() for p in (DATA/'TACTICS/MAP').glob('*.BIN')
            if re.fullmatch(r'MAP\d\d', p.stem.upper()) and
            all(p.with_suffix(ext).is_file() for ext in ('.MAP','.BMP','.VPT'))}
    game = load('prototype/data/school_return_adventures.json')['adventures']
    timetable = load('prototype/data/new_game_school_rules.json')['course_rules']['templates']
    require(len(game) == len(timetable) == 100, 'templates')
    gd = read('prototype/sim/school_return_courses.gd')
    plan = gd.split('static func _plan(', 1)[1].split('for group in range(5)', 1)[0]
    masks = re.findall(r'available_courses(?: := |\.append(?:_array)?\()(\[?[\d,]+\]?)', plan)
    masks += re.findall(r'const NOVEMBER_FOUR_IDS := (\[[\d,]+\])', gd)
    offered = set(map(int, re.findall(r'\d+', ' '.join(masks))))
    classes, adventures, scene_rows = [], [], []
    school, network = defaultdict(list), defaultdict(list)
    native = read('prototype/sim/school_native_departure.gd')
    first = re.findall(r'(?m)^\s*(\d+):\{"scene_id":(\d+),', native)
    adapted = {int(a) for a, b in first if a == b}
    adapted.update(map(int, re.findall(r'_decode_mission\(raw,\[\d+,\d+\],(\d+),', native)))
    require(adapted == {1,2,3,31,44}, 'review native departure')
    for i in range(1, 101):
        offset = 0x34bed0 + i*96
        meta, cat, key = numbers(IMAGE, offset+4, 3, 'h')
        mask = list(IMAGE[offset+58:offset+78])
        m, w = IMAGE[offset+2:offset+4]
        require(timetable[i-1] == dict(work_id=i, month=m, week=w, metadata=meta,
                category=cat, key=key, teacher_mask=mask), ('course', i))
        teachers = ' '.join(str(101+j) for j, v in enumerate(mask) if v)
        state = ('类别或键为空' if not cat or not key else '无教师标记' if not teachers
                 else '名单内' if i in offered else '名单外')
        classes.append([i, f'{m}/{w}', meta, cat, key, teachers, state])
        row = game[i-1]
        at = 0x33bed0 + 256*i
        buf = IMAGE[at:at+256]
        rounds = [dict(zip(('scene_id','selection_word'), numbers(buf,16+k*4,2,'H')))
                  for k in range(buf[15])]
        require(row == dict(id=i, sha256=sha(buf), present=buf[1], month=buf[2], week=buf[3],
                cooldown=buf[4], duration=buf[5], kind=buf[6], subkind=numbers(buf,7,1,'b')[0],
                gate=buf[14], rounds=rounds), ('adventure', i))
        enabled = all((buf[1],buf[6],buf[14]))
        path = []
        for entry in rounds:
            s = entry['scene_id']
            seen = set()
            if s == 0:
                path.append('0')
            while s > 0:
                require(0 < s < 256 and s not in seen, ('scene', i, s))
                seen.add(s)
                path.append(str(s))
                school[s].append(str(i) if enabled else str(i)+'*')
                s = next_scene(s)
        status = ('模板关闭' if not enabled else '场景为零' if path == ['0'] else
                  '原档出击适配' if i in adapted else '默认入口未接')
        adventures.append([i, f'{buf[2]}/{buf[3]}', buf[1], buf[6], buf[14], buf[5], buf[4],
                           ' → '.join(path), status])
    for j in range(128):
        s = word(0x5ffcb2+8*j,'h')
        if 0 < s < 256 and terrain(s) in maps:
            network[s].append(str(j))
    objectives = branches(read('analysis/decomp_all/432100.c'))
    handlers = {**objectives[0], **objectives[1], 150: '436A20'}
    # A scene with no resources here may still have its own event handler.
    for s in sorted(set(handlers) | set(school) | set(network) |
                    {i for i in range(256) if terrain(i) in maps and word(0x6ad1d0+42*i,'h') == i}):
        name = terrain(s) if s < 256 else ''
        match = name in maps and word(0x6ad1d0+42*s,'h') == s
        scene_rows.append([s, name if match else '', next_scene(s) if match else '',
                           handlers.get(s, '默认断言'), ' '.join(school.get(s, ())),
                           ' '.join(network.get(s, ())), '学校表引用' if s in school else
                           '网络表引用' if s in network else '来源待核'])
    require({r[1] for r in scene_rows if r[1]} == maps and len(maps) == 45, 'terrain')
    require(len(scene_rows) == 126 and len(offered) == 44, 'route summary')
    print('routes', len(scene_rows), Counter(r[-1] for r in classes), Counter(r[-1] for r in adventures),
          'network', len(network), 'no references', sum(r[-1]=='来源待核' for r in scene_rows))
    return adventures, classes, scene_rows


def branches(source):
    # These two simple switches have no nested cases. Preserve shared labels.
    result = []
    for block in re.findall(r'switch\(\w+\) \{(.*?)\n    \}', source, re.S):
        table = {}
        pending = []
        for line in block.splitlines():
            m = re.search(r'case (\w+):', line)
            if m:
                pending.append(int(m[1], 0))
            elif pending:
                call = re.search(r'FUN__text__00([0-9a-f]{6})\(', line)
                if call:
                    action = '断言' if call[1] == '424f80' else call[1].upper()
                elif 'local_10 = 0;' in line:
                    action = '局部值置零'
                elif 'caseD_54:' in line or 'caseD_54;' in line:
                    action = '共用出口'
                else:
                    continue
                table.update(dict.fromkeys(pending, action))
                pending.clear()
        require(not pending, pending)
        result.append(table)
    require(len(result) == 2, 'unexpected switch shape')
    return result


def ai_table():
    a, b = branches(read('analysis/decomp_all/475700.c'))
    rows = [[i, a.get(i, '默认断言'), b.get(i, '默认断言')] for i in range(30)]
    print('AI', [r for r in rows if r[1] != r[2]])
    return rows



def switch_index(name, module, src):
    # Decompiler output uses one label per line. Track nested switch braces
    # to associate explicit numeric cases only with their own switch.
    src = re.sub(r'/\*.*?\*/|//[^\n]*|"(?:\\.|[^"\\])*"',
                 lambda m: '\n' * m[0].count('\n'), src, flags=re.S)
    # Join wrapped tests without changing the original line numbering.
    src = re.sub(r'\bswitch\s*\([^{}]*?\)\s*\{',
                 lambda m: ' '.join(m[0].split()) + '\n' * m[0].count('\n'), src)
    stack, depth, rows = [], 0, []
    for pos, line in enumerate(src.splitlines(), 1):
        m = re.search(r'\bswitch\s*\((.*)\)\s*\{', line)
        if m:
            row = [name.upper(), pos, module, m[1], [], 0]
            rows.append(row)
            stack.append((depth, row))
        if stack:
            active = stack[-1][1]
            case = re.search(r'\bcase\s+([^:]+):', line)
            if case:
                active[4].append(case[1])
            if re.search(r'\bdefault\s*:', line):
                active[5] = 1
        depth += line.count('{') - line.count('}')
        while stack and stack[-1][0] >= depth:
            stack.pop()
    for row in rows:
        values = row[4]
        row[4] = len(values)
        row.append(' '.join(str(int(k, 0)) if re.fullmatch(r'0x[\da-f]+|\d+', k)
                            else k for k in values))
    return rows


def wait_handlers(text):
    waiting = text.split('switch(*(ushort *)(param_1 + 0x22)) {', 1)[1]
    waiting = waiting.split('if ((local_20 & 0xff) == 1)', 1)[0]
    targets = {}
    for part in re.split(r'\bbreak;', waiting):
        labels = re.findall(r'case (\w+):', part)
        calls = re.findall(r'FUN__text__00([0-9a-f]{6})\(', part)
        for label in labels:
            require(calls, label)
            targets[int(label, 0)] = ' / '.join(c.upper() for c in calls)
    require(targets[12] == '4CCB90' and targets[51] == '4CCE20'
            and targets[151] == '4DB270 / 4DB120', 'VM waits')
    return targets


def functions():
    modules = {p.stem:p.parent.name for p in (ROOT/'analysis/decomp_modules').glob('*/*.c')}
    refs, entries, switches_all = Counter(), [], []
    for path in sorted((ROOT/'analysis/decomp_all').glob('*.c')):
        name = path.stem
        src = path.read_bytes().decode('latin1').replace('\r','')
        module = modules.get(name, '')
        calls = re.findall(r'FUN__text__00([0-9a-f]{6})\s*\(', src)
        # Ignore the function declaration. Counts are unique caller sites by file.
        refs.update(set(calls)-{name})
        switches = re.findall(r'\bswitch\s*\(', src)
        if switches:
            switches_all.extend(switch_index(name, module, src))
        labels = re.findall(r'\bcase\s+([^:\n]+):', src)
        indirect = len(re.findall(r'\(\*\*\(code \*\*|\(\*\(code \*|\(\*pcVar\d+\)\(', src))
        hints = sorted(set(re.findall(r'\\([\w.-]+\.(?:cpp|c|h))"', src, re.I)))
        entries.append([name.upper(), module, len(switches), len(labels), indirect,
                        ' '.join(hints[:3]), src.count('WARNING:')])
    for r in entries:
        r.append(refs[r[0].lower()])
    names = {r[0].lower() for r in entries}
    missing = sorted(set(refs)-names)
    require(set(modules) <= names, 'missing module')
    print('C', len(entries), len(modules), len(set(modules.values())),
          'switches, labels, indirect hints, no incoming', sum(r[2] for r in entries),
          sum(r[3] for r in entries), sum(bool(r[4]) for r in entries),
          sum(not r[-1] for r in entries), 'missing files', len(missing), missing[:10])
    require(sum(r[2] for r in entries) == len(switches_all) and
            sum(r[3] for r in entries) == sum(r[4] for r in switches_all), 'missing switches')
    return entries, missing, switches_all


def review():
    source = MD.read_text(encoding='utf8')
    rows, ports, lines = [], {}, {}
    section = ''
    for line in source.splitlines():
        if re.match(r'## [A-Z] ', line):
            section = line[3:]
        elif re.match(r'^\| [A-Z]\d\d \|', line):
            row = line[2:-2].split(' | ')
            require(len(row) == 7 and row[0][0] == section[0], row)
            links = re.findall(r'\[([^\]]+)\]\(([^)]+)\)', row[6])
            require(len(links) >= 2, row[0])
            rows.append([row[0], section, *row[1:6], links])
        elif re.match(r'^\| (已验证|已移植|不需要|平台替代) \|', line):
            status, addresses = line[2:-2].split(' | ')
            for a in addresses.split():
                require(a not in ports, a)
                ports[a] = status
    for label, path in re.findall(r'\[([^\]\n]+)\]\(([^)]+)\)', source):
        if path in {OUT.name+'#'+k for k in ('upstream','candidates','variants','activation','residual','paths','reload','fixed','loaders','values',
                 'fourth','runtime','residual5','indirect','witness','dispatch','appendix','tasks','skills','effects','vectors','internal','frames','coverage',
                 'return6','cumulative','timeline','live','work','slots6','exit6','requests','handoffs','conditions','source6','effect6',
                 'seven','finale','lastlive','tasks7','sites7','sweep','extra7','missed7','init7','publish','title7','save7','special7','tasksplus','audio7','rules7','summons','reserves','bases','gates','jobs','delivery','lethal','order7','ops7','sub7','check7','timers7','events7','storage7','annotations7','pair7','interior7')}:
            require("'#"+path.partition('#')[2]+"'" in PAGE, path)
            continue
        base, _, num = path.partition('#L')
        p = (MD.parent / base).resolve()
        require(p.is_relative_to(ROOT) and (p.exists() or p == OUT), path)
        if num:
            if p not in lines:
                lines[p] = len(p.read_bytes().split(b'\n'))
            require(0 < int(num) <= lines[p], (path, lines[p]))
            if ':' in label:
                require(label == f'{p.stem}:{num}', label)
    port_file = ROOT/'native/port_map.json'
    if port_file.exists():
        observed = {e['addr'][2:].upper(): e['status'] for e in load(port_file)['entries']}
        require(observed == ports, 'review changed pilot first')
    require(len(rows) == len({r[0] for r in rows}) == 142 and len(ports) == 34, 'review count')
    require(Counter(r[4] for r in rows) == Counter(
        {'样本吻合':14,'明确缺失':3,'默认缺失':8,'已见差异':11,'局部接入':99,'常规未开':7}),
        'reconcile summary with review')
    print('review', len(rows), Counter(r[4] for r in rows), 'links', sum(len(r[-1]) for r in rows))
    return rows, ports


def tables():
    require(sha(IMAGE) == SHA, 'original image identity')
    if __package__:
        from .mechanism_sweep import NEW, seventh_review
    else:
        from mechanism_sweep import NEW, seventh_review
    all_rows, ports = review()
    # Prior coverage reports refer to the original 130 identifiers.
    rows = [r for r in all_rows if r[0] not in NEW]
    files, subs, counts, samples = script_tables()
    ops = vm_table(counts, samples)
    missions, lessons, scenes = routes()
    ai = ai_table()
    funcs, absent, switches = functions()
    require(len(switches) == 506 and sum(row[4] for row in switches) == 4226, 'dispatch census')
    require(not absent and len(funcs) == 5927 and set(ports) <= {r[0] for r in funcs}, 'C exports')
    for r in funcs:
        r.append(ports.get(r[0], ''))
    db = [
        ['机制', '编号 系统 机制 原版 重制判定 规则或待解入口 接入边界与核对点 证据', rows, [4,1,3],
         '默认指从标题新局或原档进入的学级。实测含隔离执行及既有记录，静态来自代码及原表。样本吻合仅在所述范围成立。'],
        ['冒险', '任务 月/周 存在 类型 开关 期限 冷却 场景链 默认原档入口', missions, [8,3],
         '73BED0 表从编号 1 开始。30 项通过基础字段，其中 23 号首场景为 0。适配仍要求日期、账本与队伍合法。试玩另计。'],
        ['课程', '课号 月/周 元数据 类别 键 教师 返校计划', lessons, [6,5],
         '74BED0 表与返校计划 _plan 白名单并集。名单内仍要满足日期、教师、解锁和班级资格。无教师标记也可能解锁。'],
        ['场景', '场景 地形 后继 目标函数 学校任务 网络槽 来源', scenes, [6,1],
         '432100 目标分派、6AD1D0 配置、6B13F0 地形、5FFCB2 网络表。星号为常规关闭模板。网络槽只表示引用，来源待核也可能有专用入口。'],
        ['单位行为', '行为号 4697F0等于零 4697F0非零', ai, [],
         '475700 先调用 4751F0，再读单位偏移 290。双表编号 16、24、26 不同。单位 +2A7 为 0 时走右列，非 0 走左列，见 F09。'],
        ['VM 指令', '编号 旧名提示 分支地址 处理器 章节 其他ADV 战果 说明 组0 组1 章节解释器 示例偏移 等待调用', ops, [10],
         '旧名只供检索，151 与 156 见 E07。六列为静态记录数。跳过仅指 school_ybc_player 的 match 分支。19 先于表分派。等待调用列为状态 1 的候选函数，实际走向还需核条件。'],
        ['脚本', '文件 类别 边界内 旧文本 结束标记 章节对照 编号集合', files, [1,5],
         '217 个独立 YBC 与 45 个战术包。首区按代码偏移有界扫描，未判定每行可达。旧文本列用于暴露旧解析器的漏读和越界。'],
        ['战术子段', '文件 组 子段 段首偏移 记录数 结束标记 编号集合', subs, [1,5,0],
         '只列非填充段，段首为文件内十六进制偏移，组和子段从 0 起。留意第二组及 T0080、T0082、T0090。'],
        ['函数', '地址 归档模块 switch case 间接线索 源文件提示 警告 来调文件 试点标记', funcs, [1,8],
         '点击地址读反编译。来调仅数其他文件显式 FUN__text__ 引用。间接线索是指针调用文本命中，含断言陷阱。空白表示没有相应标记，不能据此判缺失。'],
        ['分支入口', '地址 行号 归档模块 判别式 标签数 默认分支 case值', switches, [2,5],
         '逐层提取 switch。数值标签按反编译表达式列出，如 4CE8F0 的 local_30 已减 5。默认分支 1 表示存在显式 default。点击地址查看所在行。'],
    ]
    if __package__:
        from .mechanism_review import extend
        from .mechanism_upstream import third_review
        from .mechanism_activation import fourth_review
        from .mechanism_runtime import fifth_review
        from .mechanism_transition import sixth_review
    else:
        from mechanism_review import extend
        from mechanism_upstream import third_review
        from mechanism_activation import fourth_review
        from mechanism_runtime import fifth_review
        from mechanism_transition import sixth_review
    extend(ROOT, DATA, IMAGE, commands, segments, db)
    third_review(ROOT, DATA, IMAGE, commands, segments, db)
    fourth_review(ROOT, DATA, IMAGE, commands, segments, db)
    sixth_review(ROOT, IMAGE, fifth_review(ROOT, IMAGE, db))
    return seventh_review(ROOT, IMAGE, db, all_rows)


PAGE = r"""<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light"><title>全游戏机制清单 · CROSS HERMIT</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#f5f4ef;color:#1a3034;font:14px/1.65 system-ui,"Microsoft YaHei",sans-serif}
header{background:#122f34;color:#fafaf4;border-top:4px solid #cf9650}header>div,main{max-width:1680px;margin:auto;padding:24px 3.4vw}
header>div{display:flex;align-items:center;justify-content:space-between;gap:20px}
h1{font-size:clamp(24px,2.2vw,36px);font-weight:650;line-height:1.3;margin:6px 0}
small{font-weight:bold;letter-spacing:.14em;color:#ecc28c}header p{margin:4px 0;color:#c3d5d4}
a{color:#136366;text-decoration:underline;text-underline-offset:3px}header a{color:#ffdda8;white-space:nowrap}
button,input,select{font:inherit;color:inherit;padding:7px 12px;border:1px solid #cbd5d2;background:white;border-radius:6px}
button,select{cursor:pointer}button:hover,a:hover{color:#b25b1d}
nav,.controls,.kpi,.pager{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
nav{border-bottom:1px solid #b5c6c4;margin:18px 0 14px;gap:2px}
nav button{background:transparent;border:0;border-bottom:3px solid transparent;border-radius:0;color:#4a5d60}
nav button[aria-pressed=true]{font-weight:700;color:#143e43;border-bottom-color:#157a76}
nav span{margin-left:7px;font:12px ui-monospace,monospace;color:#64787d}
.kpi button{display:flex;align-items:center;justify-content:space-between;flex:1;min-width:135px;gap:10px;padding:8px 14px}
.kpi b{font-size:22px;font-variant-numeric:tabular-nums}
.kpi button[aria-pressed=true]{border-color:#1c7775;box-shadow:0 0 0 1px #1c7775}
.controls input{width:min(360px,100%);flex-grow:1;max-width:490px}
.controls select{max-width:260px}.controls strong{margin-left:auto;font-size:14px}
#note{margin:11px 0;color:#4a6264}.frame{border:1px solid #cdd8d4;background:white;border-radius:8px;max-height:61vh;overflow:auto}
table{border-collapse:separate;border-spacing:0;text-align:left;width:100%;min-width:760px;font-variant-numeric:tabular-nums}
th,td{vertical-align:top;padding:10px 12px;border-bottom:1px solid #e3e9e6;overflow-wrap:anywhere}
th{position:sticky;top:0;background:#e5eeea;color:#254c4a;font-size:13px;white-space:nowrap;z-index:1}
th button{font-weight:600;background:none;border:none;padding:0;white-space:nowrap}
tr:last-child td{border-bottom:none}tbody tr:hover{background:#f5faf8}
td:first-child{font:600 14px/1.7 ui-monospace,Consolas,monospace;white-space:nowrap;color:#246263}
.sites{min-width:2000px}.sites td{max-width:230px}.sites td:nth-child(11){min-width:280px}
.sites button{padding:4px 7px}.sites td a,.sites td button{margin:0 6px 3px 0}
.origins{min-width:1720px}.origins td{max-width:195px}.origins td:nth-child(6){min-width:274px;max-width:350px}
.origins td:nth-child(3){min-width:100px}.origins td a{margin-right:6px}.origins button{padding:4px 7px}
.wide{min-width:1280px}.wide td{max-width:420px}.wide td:last-child{min-width:220px}.wide td a{margin-right:6px}
.residual{min-width:1630px}.residual td{max-width:195px}.residual td:nth-child(5){min-width:265px}
.residual td a{margin-right:6px}.wide td button,.residual td button{padding:4px 7px}
.rules{min-width:1140px;table-layout:fixed}
.rules th:nth-child(1){width:70px}.rules th:nth-child(2){width:10%}.rules th:nth-child(3){width:11%}
.rules th:nth-child(4){width:67px}.rules th:nth-child(5){width:100px}.rules th:nth-child(8){width:17%}
.rules td:nth-child(2),.rules td:nth-child(4){font-size:13px;color:#5f7476}.rules td:nth-child(3){font-weight:650}
.rules td:nth-child(8) a{display:block;font-size:12px;margin-bottom:3px}
.badge{display:inline-block;border-radius:4px;padding:2px 6px;font-weight:600;font-size:13px;background:#e7eef6;color:#315374;white-space:nowrap}
.warn{background:#fff0d6;color:#88520e}.red{background:#fee6df;color:#97382b}.ok{background:#dff3ea;color:#14604b}
.gray{background:#eeedf4;color:#575271}.pager{justify-content:flex-end;margin:14px 0}
button:disabled{color:#81918f;background:#eee;cursor:default}footer{color:#576d6e;font-size:13px}
@media(max-width:780px){header>div{display:block}.kpi button{min-width:105px;padding:4px 8px}.kpi b{font-size:18px}main{padding:13px}.frame{max-height:68vh}nav button{padding:5px 7px}}
</style></head>
<body><header><div><section><small>CROSS HERMIT　 /　 2026.12.12　 /　 05</small>
<h1>全游戏机制清单</h1><p>第七版 · 142 项机制，新增 12 项，修订 10 项。可查原版任务交接、战术脚本、召唤和占领、受击与结算，以及 5,927 个函数入口。</p></section>
<a href="game_mechanisms.md">范围、统计口径与复算 ↗</a></div></header>
<main><section class="kpi" aria-label="按重制判定筛选"></section><nav aria-label="索引"></nav>
<div class="controls"><input type="search" id="search" aria-label="搜索当前表"><span id="filters" style="display:contents"></span>
<button id="clear">清除筛选</button><strong id="total" aria-live="polite"></strong></div>
<p id="note"></p><div class="frame" tabindex="0"><table><thead></thead><tbody></tbody></table></div>
<div class="pager"><button id="prev">上一页</button><span id="position"></span><button id="next">下一页</button></div>
<footer>代码基线 a033bd4a 加本地寻路试点。数据内嵌，证据链接需同目录仓库。点击表头排序，搜索只作用于当前表。本轮复读历史记录并重跑隔离探针，未重跑整局。</footer>
</main><script>
const db=__INVENTORY__;
const namesOfFunctions=new Set(db[8][2].map(r=>r[0]));
const $=s=>document.querySelector(s);
function el(tag,text='',css=''){const node=document.createElement(tag);node.textContent=text;node.className=css;return node}
function button(text,click){let b=el('button',text);b.onclick=click;return b}
function link(text,path){let a=el('a',text);a.href=path;a.target='_blank';a.rel='noopener';return a}
const colors={'明确缺失':'red','默认缺失':'red','已见差异':'warn','待核':'gray','常规未开':'gray','局部接入':'','样本吻合':'ok'};
const badge=t=>el('span',t,'badge '+colors[t]);
const count=50,nav=[],cards=[],query=$('#search');
let tab=0,page=0,sort=-1,sign=1,selects=[],columns=[];
for(const title of Object.keys(colors)){
  if(!db[0][2].some(r=>r[4]===title))continue;
  let b=button('',()=>openTable(0,tab===0&&selects[0].value===title?'':title));
  b.append(badge(title),el('b',String(db[0][2].filter(r=>r[4]===title).length)));
  $('.kpi').append(b);cards.push([b,title])
}
db.forEach(([title,_,rows],i)=>{
  let b=button(title,()=>openTable(i));b.append(el('span',String(rows.length)));nav.push(b);$('nav').append(b)
});
$('nav').prepend(...[66,0,96,97,67,69,70,68,71,72,98,73,74,81,82,83,84,85,86,87,88,89,90,91,92,93,94,95,75,76,77,78,79,80,54,56,58,55,57,61,60,64,65,62,63,59,41,53,42,43,44,52,45,47,48,49,51,50,46,33,34,35,39,38,40,36,37,26,27,28,29,30,31,32,10].map(i=>nav[i]));
function restart(){page=0;draw()}
function openTable(i,first=''){
  tab=i;$('.frame').scrollLeft=0;query.value='';sort=-1;sign=1;nav.forEach((b,j)=>b.setAttribute('aria-pressed',j===i));
  const [title,names,rows,filters,note]=db[i];columns=names.split(' ');
  query.placeholder='搜索'+title+'，可输入多个关键词';$('#note').textContent=note;
  $('table').className=[0,10,26,33,41,54,66].includes(i)?'rules':i===27?'origins':i===35?'residual':i===43?'sites':i>=67?'wide':[55,56,57,58,59,60,61,62,63,64,65,42,44,45,46,47,48,49,50,51,52,14,19,20,21,22,23,25,28,29,31,34,37,38,39].includes(i)?'wide':'';$('#filters').replaceChildren();
  selects=filters.map((k,j)=>{
    let s=el('select');s.setAttribute('aria-label',columns[k]);
    for(let val of ['*',...Array.from(new Set(rows.map(r=>r[k]))).sort()]){
      let op=el('option',val==='*'?'全部'+columns[k]:val===''?'未标记':String(val));op.value=val;s.append(op)
    }
    if(j===0&&first)s.value=first;s.onchange=restart;$('#filters').append(s);return s
  });restart()
}
function findAddress(i,name){openTable(i);query.value='='+name;restart()}
function cell(row,k){
  const box=el('td'),v=row[k];
  if([0,10,26,33,41,54,66].includes(tab)&&k===7){v.forEach(([label,p])=>box.append(link(label,p)))}
  else if([0,10,26,33,41,54,66].includes(tab)&&k===4)box.append(badge(v));
  else if([8,9,19,20,21,24,25,27,28,34,35,36,37,40,71,72,73,98].includes(tab)&&k===0&&v)box.append(link(v,'../analysis/decomp_all/'+v.toLowerCase()+'.c'+([9,19].includes(tab)?'#L'+row[1]:'')));
  else if((tab===3&&k===3||tab===4&&k>0||tab===5&&k===3||tab===12&&k===3||tab===14&&k===9||tab===18&&k>=3||tab===23&&k===0||tab===34&&k===3)&&namesOfFunctions.has(v))
    box.append(link(v,'../analysis/decomp_all/'+v.toLowerCase()+'.c'));
  else if(tab===34&&k===2||tab===27&&k===4&&v==='未见外部引用')box.append(button(v,()=>findAddress(35,row[0])));
  else if(tab===35&&k>=10&&v)box.append(button(String(v),()=>findAddress(36,row[0])));
  else if(tab===27&&k===14&&v)box.append(button(String(v),()=>findAddress(28,row[0])));
  else if(tab===20&&k===1&&v==='待找上游')box.append(button('查第三版',()=>findAddress(27,row[0])));
  else if((tab===19&&k===5||tab===20&&(k===5||k===6)||tab===22&&k===2||tab===27&&k===7||tab===35&&(k===8||k===9))&&v){
    for(let name of v.split(' '))box.append(namesOfFunctions.has(name)?link(name,'../analysis/decomp_all/'+name.toLowerCase()+'.c'):name)
  }
  else if(tab===42&&[8,9].includes(k)&&v)box.append(button(String(v),()=>findAddress(k===8?51:44,row[0])));
  else if(tab===43&&k===4&&v)box.append(button(String(v),()=>findAddress(44,row[0])));
  else if(tab===43&&k===5&&v){
    const i=v==='探针'?45:v==='附加段'?46:50;
    box.append(button(v,()=>row[0]==='56DF38'?openTable(50):findAddress(i,row[0])))
  }
  else if(tab===43&&k===13&&v)box.append(button(v,()=>findAddress(52,row[0])));
  else if(tab===44&&k===3||tab===52&&k===4)box.append(link(v,'../'+v));
  else if(tab===96&&k===0)box.append(button(v,()=>findAddress(72,v)));
  else if(tab===96&&k===3)box.append(link(v,'../'+v+'#L'+row[4]));
  else if(tab===67&&k===1&&row[10])box.append(button(String(v),()=>{
    openTable(68,row[0]);selects[1].value=String(v);restart()
  }));
  else if(tab===69&&k===2&&row[6])box.append(button(v,()=>{
    openTable(68);selects[3].value=row[0];selects[2].value='相邻栈与虚表';restart()
  }));
  else if(tab===70&&[0,5,6].includes(k)&&v)box.append(button(v,()=>findAddress(k===0?55:k===5?68:74,row[0])));
  else if([68,74].includes(tab)&&k===0)box.append(button(v,()=>findAddress(70,v)));
  else if(tab===71&&k===3&&v==='补查180')box.append(button(v,()=>findAddress(72,row[0])));
  else if(tab===55&&k===0)box.append(button(v,()=>findAddress(43,v)));
  else if(tab===55&&[4,5].includes(k)&&v)box.append(button(v,()=>findAddress(k===4?57:62,row[0])));
  else if([57,62].includes(tab)&&k===0)box.append(button(v,()=>findAddress(55,v)));
  else if(tab===56&&k===1&&row[10])box.append(button(String(v),()=>{
    openTable(57,row[0]);selects[1].value=String(v);restart()
  }));
  else if(tab===58&&k===2&&row[5])box.append(button(v,()=>{
    openTable(57);selects[3].value=row[0];selects[2].value='相邻栈与虚表';restart()
  }));
  else if(tab===53&&k===0)box.append(button(v,()=>openTable(43,v)));
  else if((tab===42&&[0,7].includes(k)||tab===43&&[6,11,12].includes(k)||tab===44&&k===6||
    tab===45&&k===4||tab===47&&[0,1,3,4].includes(k)||tab===48&&k===1||tab===50&&[1,3,4,5].includes(k)||
    tab===51&&k===0||tab===52&&k===2)&&v){
    for(let name of String(v).split(' ')){
      box.append(namesOfFunctions.has(name)?link(name,'../analysis/decomp_all/'+name.toLowerCase()+'.c'):name,' ')
    }
  }
  else box.textContent=v===''?'—':v;
  return box
}
function draw(){
  cards.forEach(([b,t])=>b.setAttribute('aria-pressed',tab===0&&selects[0].value===t));
  const [, ,all,filters]=db[tab],terms=query.value.toLowerCase().trim().split(/\s+/).filter(Boolean);
  let rows=all.filter(r=>filters.every((k,j)=>selects[j].value==='*'||selects[j].value===String(r[k])) &&
    terms.every(t=>[27,28,34,35,36,37,42,43,44,45,46,50,51,52,55,57,58,59,62,68,70,71,72,73,74,96,98].includes(tab)&&t.startsWith('=')?r[0].toLowerCase()===t.slice(1):r.join(' ').toLowerCase().includes(t)));
  if(sort>=0)rows.sort((a,b)=>sign*(typeof a[sort]==='number'&&typeof b[sort]==='number'?
      a[sort]-b[sort]:String(a[sort]).localeCompare(String(b[sort]),'zh-CN',{numeric:true})));
  const hdr=el('tr');
  columns.forEach((name,k)=>{let th=el('th');th.scope='col';
    th.append(button(name+(sort===k?(sign===1?' ↑':' ↓'):''),()=>{
      sign=sort===k?-sign:1;sort=k;restart()
    }));hdr.append(th)});
  $('thead').replaceChildren(hdr);
  const body=$('tbody');body.replaceChildren();
  for(let row of rows.slice(page*count,(page+1)*count)){
    let tr=el('tr');row.forEach((_,k)=>tr.append(cell(row,k)));body.append(tr)
  }
  if(!rows.length){let tr=el('tr'),td=el('td','没有匹配项，请调整搜索或筛选条件。');td.colSpan=columns.length;tr.append(td);body.append(tr)}
  $('#total').textContent=rows.length+' / '+all.length+' 条';
  $('#position').textContent=(rows.length?page+1:0)+' / '+Math.ceil(rows.length/count);
  $('#prev').disabled=page===0;$('#next').disabled=(page+1)*count>=rows.length;$('.frame').scrollTop=0
}
$('#prev').onclick=()=>{page--;draw()};$('#next').onclick=()=>{page++;draw()};
$('#clear').onclick=()=>openTable(tab);query.oninput=restart;
function start(){
  if(location.hash==='#candidates')openTable(27,'规则候选');
  else if(location.hash==='#upstream')openTable(27);
  else if(location.hash==='#variants')openTable(29);
  else if(location.hash==='#activation')openTable(34);
  else if(location.hash==='#residual')openTable(35);
  else if(location.hash==='#paths')openTable(39);
  else if(location.hash==='#reload')openTable(38);
  else if(location.hash==='#fixed')openTable(37);
  else if(location.hash==='#loaders')openTable(40);
  else if(location.hash==='#values')openTable(36);
  else if(location.hash==='#fourth')openTable(33)
  else if(location.hash==='#runtime')openTable(41)
  else if(location.hash==='#residual5')openTable(42)
  else if(location.hash==='#indirect')openTable(43)
  else if(location.hash==='#witness')openTable(44)
  else if(location.hash==='#dispatch')openTable(45)
  else if(location.hash==='#appendix')openTable(46)
  else if(location.hash==='#tasks')openTable(47)
  else if(location.hash==='#skills')openTable(48)
  else if(location.hash==='#effects')openTable(49)
  else if(location.hash==='#vectors')openTable(50)
  else if(location.hash==='#internal')openTable(51)
  else if(location.hash==='#frames')openTable(52)
  else if(location.hash==='#coverage')openTable(53)
  else if(location.hash==='#return6')openTable(54)
  else if(location.hash==='#cumulative')openTable(55)
  else if(location.hash==='#timeline')openTable(56)
  else if(location.hash==='#live')openTable(57)
  else if(location.hash==='#work')openTable(58)
  else if(location.hash==='#slots6')openTable(59)
  else if(location.hash==='#exit6')openTable(60)
  else if(location.hash==='#requests')openTable(61)
  else if(location.hash==='#handoffs')openTable(62)
  else if(location.hash==='#conditions')openTable(63)
  else if(location.hash==='#source6')openTable(64)
  else if(location.hash==='#effect6')openTable(65)
  else if(location.hash==='#seven')openTable(66)
  else if(location.hash==='#finale')openTable(67)
  else if(location.hash==='#lastlive')openTable(68)
  else if(location.hash==='#tasks7')openTable(69)
  else if(location.hash==='#sites7')openTable(70)
  else if(location.hash==='#sweep')openTable(71)
  else if(location.hash==='#extra7')openTable(72)
  else if(location.hash==='#missed7')openTable(73)
  else if(location.hash==='#init7')openTable(74)
  else if(location.hash==='#publish')openTable(75)
  else if(location.hash==='#title7')openTable(76)
  else if(location.hash==='#save7')openTable(77)
  else if(location.hash==='#special7')openTable(78)
  else if(location.hash==='#tasksplus')openTable(79)
  else if(location.hash==='#audio7')openTable(80)
  else if(location.hash==='#rules7')openTable(81)
  else if(location.hash==='#summons')openTable(82)
  else if(location.hash==='#reserves')openTable(83)
  else if(location.hash==='#bases')openTable(84)
  else if(location.hash==='#gates')openTable(85)
  else if(location.hash==='#jobs')openTable(86)
  else if(location.hash==='#delivery')openTable(87)
  else if(location.hash==='#lethal')openTable(88)
  else if(location.hash==='#order7')openTable(89)
  else if(location.hash==='#ops7')openTable(90)
  else if(location.hash==='#sub7')openTable(91)
  else if(location.hash==='#check7')openTable(92)
  else if(location.hash==='#timers7')openTable(93)
  else if(location.hash==='#events7')openTable(94)
  else if(location.hash==='#storage7')openTable(95)
  else if(location.hash==='#annotations7')openTable(96)
  else if(location.hash==='#pair7')openTable(97)
  else if(location.hash==='#interior7')openTable(98)
  else openTable(66)
}
window.addEventListener('hashchange',start);start();
</script></body></html>
"""


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--check', action='store_true', help='rebuild in memory and verify saved page')
    args = cli.parse_args()
    db = tables()
    for title, columns, rows, _, _ in db:
        require(all(len(r) == len(columns.split()) for r in rows), title)
    # Keep one index record per line to make future changes readable in Git.
    def encode(value):
        return json.dumps(value, ensure_ascii=False, separators=(',', ':')).replace('<', r'\u003c')

    blocks = []
    for title, columns, rows, filters, note in db:
        data_rows = '[\n' + ',\n'.join(map(encode, rows)) + '\n]'
        blocks.append('[' + ','.join([encode(title),encode(columns),data_rows,
                                      encode(filters),encode(note)]) + ']')
    data = '[\n' + ',\n'.join(blocks) + '\n]'
    page = PAGE.replace('__INVENTORY__', data)
    if args.check:
        require(OUT.read_text(encoding='utf8') == page, 'index out of date')
    else:
        OUT.write_text(page, encoding='utf8', newline='\n')
    print('checked' if args.check else 'wrote', OUT.name, len(page.encode('utf8')), 'bytes')


if __name__ == '__main__':
    main()
