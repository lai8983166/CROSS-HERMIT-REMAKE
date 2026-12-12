"""Audit the tactics VM against installed bytecode and the original x86.

The old CODE_ strings are hints only. Keep the original VM table intact.
No Unicorn, live game, save, or generated probe output needed for these tables.
"""
from collections import Counter, defaultdict
from struct import unpack_from
from typing import NamedTuple

if __package__:
    from .mechanism_callbacks import _edges, _expect, _raw, _word
else:
    from mechanism_callbacks import _edges, _expect, _raw, _word


def _need(ok, label):
    if not ok:
        raise ValueError(f'Tactics VM evidence changed at {label}')


class Instruction(NamedTuple):
    pc: int
    op: int
    size: int
    args: tuple


def _load(root):
    # Import lazily so this module can be called by game_mechanisms.py.
    if __package__:
        from .game_mechanisms import commands, segments
    else:
        from game_mechanisms import commands, segments
    for path in sorted((root/'CROSS HERMIT/CROSS HERMIT/DATA/TACTICS/SCRIPT').glob('*.BIN')):
        data = path.read_bytes()
        for g, i, start, end in segments(data):
            rows = [Instruction(pc, op, size, unpack_from(f'<{(size-4)//4}I', data, pc+4))
                    for pc, op, size in commands(data, start, end)]
            yield (path.stem, g, i), start, rows


def _paths(rows):
    """Prove the first branch from 167, then retain both arms of every later IF.

    PC is relative to the code start. Never walk an anomalous segment this way.
    """
    if len(rows) == 1:
        _need(rows[0].op == 19, 'empty')
        return {rows[0].pc}, set(), '否'
    read, test = rows[:2]
    _need((read.op, read.args, test.op, test.args[:3]) == (167, (0,), 8, (1, 0, 0x20000001)),
          read.pc)
    code = {r.pc: r for r in rows}

    def walk(pc):
        seen, todo, ends = set(), [(pc, 0)], set()
        while todo:
            pc, request = todo.pop()
            if (pc, request) in seen:
                continue
            seen.add((pc, request))
            r = code[pc]
            if r.op == 166:
                _need(r.args in ((0x20000000,), (0x20000001,)), 'request')
                request = r.args[0] & 1
            if r.op in (8, 11):
                todo.append((read.pc + r.args[-1], request))
            if r.op not in (11, 19):
                todo.append((pc + r.size, request))
            if r.op == 19:
                ends.add(request)
        _need(ends, 'no END')
        return {read.pc, test.pc} | {pc for pc, _ in seen}, ends
    check, ends = walk(test.pc + test.size)
    show, _ = walk(read.pc + test.args[-1])
    return check, show, '有条件' if len(ends) > 1 else '是' if 1 in ends else '否'


def _operand(n):
    kind, value = divmod(n, 0x10000000)
    if kind == 0:
        return f'V{value}'
    _need(kind == 2, 'literal')
    return value


def _reference(key, r):
    return f'{key[0]} {key[1]}/{key[2]} +{r.pc:X}'


# The first address after the handler is taken from the direct calls, not the name.
_EFFECTS = {
    5: '将右值写入变量。4C1EB0按高4位取本地、全局、立即值或−1。',
    6: '4C1FC0按运算号求值，写回第二参数。四条均为V0加1，随后164写回字节。',
    8: '4C2060比较。1–6依次为等、不等、大于、大于等于、小于、小于等于。真时写代码内偏移并清步长。',
    11: '无条件改代码内偏移并清本次步长。',
    12: '4C1E20设置计数，4CCB90用加一前的旧值判断。',
    17: '4C2120用短索引取文本。有活动框时分段追加，末段另取4CB080。',
    19: '分派前结束，4CE090清当前段，4CE800检查停音。预检结束也走此处。',
    20: '写VM模式字节+9228。',
    21: '复位十组面板和文字、五组附加显示。',
    23: '4CC600、4CC0F0设置面板和人物。现有战术记录不够读完三参数。',
    24: '第二参数0/1调4CC7D0，2/3调4CC8D0。偶数不等，奇数等面板。实包仅1和3。',
    26: '4CC600、4CC0F0重设显示，再经4CC8D0、4CC500切换。',
    27: '4CC600、4CC0F0设置后调4CC7D0。',
    29: '4CC600、4CC0F0、4CC3E0、4CC810依次设置并启动组合显示。',
    30: '同29，等待面板和人物均就绪。',
    31: '4CC8D0、4CC540收起组合显示。',
    32: '同31，等面板和人物均就绪。',
    33: '4CC0F0设置指定框的人物和脸。',
    36: '等待活动框人物动作结束。',
    40: '4CC0F0传人物号−1更换脸，等人物就绪。',
    42: '4CC500收起指定人物，等人物就绪。',
    43: '选择当前文字框。',
    44: '4CADE0清当前框文字。',
    47: '4CB120设置文字参数。',
    48: '4CB120复位文字参数。',
    49: '检查十组文字全部就绪。',
    50: '文字全部就绪或按键/鼠标快进。快进时调4CB6A0。',
    51: '检查键号39h或4CCB30返回的低三位。',
    55: '4C76B0启动淡变。',
    56: '同55，等待4C7AB0。',
    96: '4E1FA0类型0，向7F7C18写32位。第一参数为值，第二参数为索引。',
    97: '4E1FA0类型1，向7F7D18写16位。',
    98: '4E1FA0类型2，向7F7E18写8位。',
    99: '4E1FA0类型3，向7F7F18按每32位高位在先写布尔值。',
    100: '4E21F0类型0读32位，再经4C1F40写变量。战术记录均缺第三参数。',
    112: '4987C0 → 47FCF0，指定工作槽以给定格为中心、范围10搜落点。成功才经480040排出场命令4，消费者48E790。',
    113: '497210设置原格号开关。每项4字节，开关在脚本工作区+19+4×号。',
    114: '497350遍历100项，把所有映射值为源号的项换成目标号。开关和阵营掩码不随之搬移。',
    115: '497460 → 43BD00，按格坐标写原始事件字节。两条均缺第三参数。',
    117: '4978C0从0起增，每步截断38912除以计数。到期+249A置2。60次后38880，30次后38910。497C90右移8位，两者均得151。',
    118: '497980从38912起减，同117步长。到期+249A置0。60次后32，30次后2，497C90右移8位均得0。',
    120: '498010把目标格换为视口左上角，横×32−496、纵×16−277，限地图边界。实包第三参数为0。',
    124: '498FC0 → 455420，注册单次脚本。槽、组、段、倒数。到期经455560预检，随后释放。',
    125: '499050 → 4558E0，注册重复脚本，另存周期。455950减至恰好0时预检。',
    126: '4974B0 → 43BB90，读坐标上的原格号到变量，不经过开关和映射。仅异常段有记录。',
    129: '42E240只把四参数求值到VM暂存区，未见实际开关写入。战术记录均只有头。',
    130: '4988D0 → 47FC60 → 47FE70，在阵营4–15的非在场名单按组搜落点，共享去重。成功经480040排命令4。',
    133: '498DB0按组修改AI，见召唤与占领。',
    136: '499560按第一参数二次分派，实包13种，见战术子命令。',
    137: '499370 → 466640设置演出槽，传像素坐标、动作和跟随参数。',
    138: '4993D0 → 466640，坐标换为格心（横×32+16、纵×16+8）。',
    139: '499430 → 466640，模式2，第三参数写演出槽+0E。',
    140: '4994E0 → 466780，清指定演出槽动画。',
    141: '4992D0 → 467850，参数0排(1,0)，1排(2,1)。46B470内4678C0消费，两者都暂停三类计时，后者保留+108B34/35。',
    142: '497DF0按指定工作槽的16.16坐标求格，再交498010移动视口。',
    146: '4997D0按第二参数取值，经4C1F40写第一参数。实包8种，见战术子命令。',
    148: '4D0FB0读+8、+C到暂存区。战术记录只有头，不能据此判作战果写入。',
    159: '4E2760类型1，在809348+28按索引读有符号16位到变量。',
    160: '4E2760类型2，在809348+50读有符号8位到变量。',
    161: '4E2760类型3，在809348+78按32位高位在先取一位。',
    163: '4E29E0类型1，向809348+28写低16位。',
    164: '4E29E0类型2，向809348+50写低8位。',
    165: '4E29E0类型3，向809348+78写一位，非零为1。',
    166: '496DF0按参数非零置脚本工作区+1。4551C0预检结束才由496E30读出。',
    167: '496DC0读脚本工作区+0到变量。预检时为0，通过后496D80设为1，重绑同段才走播放分支。',
}


_SUB = {
    136: {
        20: (0x4972b0, '按事件号改16位阵营掩码。496F10用映射后的号查掩码，阵营n对应1左移n。'),
        21: (0x497d10, '记视口参考点到+24C0/+24C2。横加512、纵加285，并限地图宽高。'),
        22: (0x497f90, '以保存的参考点求格，调用498010移回视口。'),
        23: (0x497ec0, '以497500读出的触发者所在格为目标，调用498010。'),
        24: (0x498a40, '触发者在用且状态1才经4801E0、480320排命令17。48F0B0请求行为27，479E40阶段0清理、请求11并转状态0。'),
        25: (0x498f30, '4809A0为指定槽排命令14，+6为新阵营。消费者48EF60，见占领。'),
        26: (0x4990a0, '456340启动覆盖显示。四条均为类型0、比例100。4563D0从渐入转输入或定时，再渐出。'),
        27: (0x499520, '仅T0017。434C40建候选组并抽取，非65535才恢复该组、改AI并选落点。仍安排0/20，倒数1800加随机值模16200。'),
        28: (0x498c40, '498BE0 → 455D40登记延迟增援，依次为倒数、槽、组、横、纵、范围。455FB0到期直接调4988D0。'),
        31: (0x499200, '4567F0清32个候选短整数，空项−1。'),
        32: (0x499240, '456960用4568C0找第一个空位，写入组号。'),
        33: (0x498e60, '47F9D0 → 47FA40遍历阵营4–15和250槽。同组、在用且状态2–4者改为2，+14/+1A回填+16/+1C。'),
        34: (0x4976e0, '4567B0写脚本工作区+3。458BE0在菜单入口读取并加7交4998B0。'),
    },
    146: {
        0: (0x497560, '触发者的战斗记录+A4，即阵营。'),
        1: (0x499160, '250减模板序号，得到工作槽。'),
        2: (0x496fd0, '下界加467E00返回值模（上界−下界+1），含两端。467E00取旧种子高16位与32767，并推进种子。'),
        4: (0x497630, '250减触发者工作槽，得到模板序号。'),
        5: (0x499280, '4569B0复制非空候选，按个数做随机两两交换，再取首个通过430980(组,0)者。排除有46A550匹配者在场的组。未选中返回65535。'),
        6: (0x499010, '4554C0按升序找第一个空单次计时槽。满表走断言，继续时返回−1。'),
        7: (0x497500, '触发者工作槽，读脚本工作区+24BC。'),
        8: (0x4970a0, '当前场景号，读7F4488的有符号短整数。'),
    },
}


_CONDITIONAL = {
    ('T0001', 0, 27): '共享位1为1才请求。',
    ('T0001', 1, 2): '共享位4为1才请求。为0时预检即执行136.24并把字节1加1。通过时播放末段也执行这两项并清位4。',
    ('T0007', 1, 2): '模板序号2（工作槽248）才关事件2并请求，播放写共享位0。',
    ('T0011', 1, 1): '预检取有符号字节0，加1并写低8位。以截断前结果小于10为请求条件。正常从0起的前九次才播放。',
}

_FIXED_CENTER = {
    ('T0014', 0, 21): (0x16b0, 2, [(101, 129), (62, 163), (49, 78)]),
    ('T0021', 0, 20): (0xafc, 1, [(3, 143), (123, 4)]),
    ('T0154', 0, 20): (0xafc, 1, [(3, 143), (123, 4)]),
}


def _center_note(key, rows):
    # 146.2 returning into V5 followed by an IF on V4. Distinguish
    # a target center passed to 4988D0 from a successful placement.
    pc, high, centers = _FIXED_CENTER[key]
    code = {r.pc: r for r in rows}
    draw, test = code[pc], code[pc+28]
    _need((draw.op, draw.args[:4]) == (146, (5, 0x20000002, 0x20000000, 0x20000000+high))
          and (test.op, test.args[:3]) == (8, (1, 4, 0x20000001)), key)
    _need([tuple(map(_operand, r.args[1:3])) for r in rows if r.op == 130] == centers,
          ('centers', key))
    _need(code[pc+48].op == 130 and code[pc+48].args[3] == 0x20000003, 'first center')
    gate = 'V4初值0' if high == 2 else '位0须为1，V4为20–26且25改为26'
    x, y = centers[0]
    return (f'+{pc:X}抽0–{high}写V5，+{test.pc:X}却比较V4与1。{gate}。'
            f'选到候选组后只向4988D0请求中心({x},{y})、范围3。')


def _label(r):
    if r.op in _SUB:
        return f'{r.op}.{_operand(r.args[r.op == 146])}'
    return str(r.op)


def _operations(rows, path):
    # Count physical instructions, not loop iterations or exclusive branches.
    counts = Counter(_label(r) for r in rows if r.pc in path and 96 <= r.op < 166)
    return ' '.join(f'{k}×{v}' if v > 1 else k for k, v in counts.items()) or '无'


def _timing(key, r, stage, gate, keys):
    if r.op == 136:
        _, ticks, slot, group, x, y, radius = map(_operand, r.args)
        _need(0 <= slot < 32 and ticks > 0, 'reinforcement')
        kind, target = '延迟增援', f'组{group} 格({x},{y}) 范围{radius}'
    else:
        slot, group, index, ticks = map(_operand, r.args)
        _need((key[0], group, index) in keys, f'target {key}')
        kind = '单次脚本' if r.op == 124 else '重复脚本'
        target = f'{group}/{index}'
    return [*key, f'{r.pc:X}', stage, gate, _label(r), kind, slot, ticks, target]


def _events(root, db, scripts, paths):
    terrain = defaultdict(set)
    package_col = db[3][1].split().index('脚本表')
    for row in db[3][2]:
        if row[1]:
            terrain[row[package_col]].add(row[1])
    maps = {}
    for name in sorted(set().union(*(terrain[p] for p, g, i in scripts if g))):
        data = (root/f'CROSS HERMIT/CROSS HERMIT/DATA/TACTICS/MAP/{name}.BIN').read_bytes()
        width, height = unpack_from('<HH', data, 4)
        _need(width*height == len(data[18::6]), name)
        maps[name] = Counter(data[18::6])
    changes = defaultdict(lambda: defaultdict(list))
    for key, (check, show, gate) in paths.items():
        p, g, i = key
        for r in scripts[key]:
            if r.op == 113 or (r.op == 136 and r.args[0] == 0x20000014):
                event, n = map(_operand, r.args[:2] if r.op == 113 else r.args[1:3])
                kind = ('开' if n else '关') if r.op == 113 else f'掩码{n:04X}'
                changes[p, event][kind].append(f'{g}/{i}+{r.pc:X}')
    out = []
    for key, rows in scripts.items():
        p, g, i = key
        if not g:
            continue
        cell = '、'.join(f'{m}×{maps[m][i]}' for m in sorted(terrain[p]))
        log = changes[p, i]
        mask = '、'.join(f'{k[2:]} {site}' for k in log if k.startswith('掩码') for site in log[k])
        if key not in paths:
            gate, rule = '异常段', '不按正常分支解释。'
        else:
            check, show, gate = paths[key]
            rule = _CONDITIONAL.get(key, '')
            if p in ('T0014', 'T0015', 'T0037', 'T0040'):
                rule = '预检把触发者工作槽写共享短整数0，置位0，不请求播放。'
            elif p in ('T0002', 'T0017') and i == 2:
                rule = '预检置位0，不请求播放。'
            elif p == 'T0001' and i == 3:
                rule = '预检即执行136.24，并把共享字节2加1。'
            elif p == 'T0010':
                rule = (f'关{i}、开{i+1}，注册0/{20+i}。' if i < 6 else
                        '预检置位0、关6。每个事件区在MAP10有37格。')
            elif p == 'T0013':
                rule = f'关{i}并置位{i-1}。位0、1、2齐全才执行136.26和136.34。'
            elif p == 'T0068':
                rule = '预检置位0、关1，不请求。播放侧的136和117不能据记录认定执行。'
            elif p == 'T0086' and i == 1:
                rule = '预检96–99写7F7C18等区域，未见166。114把1映射到0及113开2均在播放侧。'
            elif len(rows) == 1:
                rule = '只有19。'
            elif p == 'T0017':
                rule = '未见113开1。434850另读原始格1阵营0人数，与这里的脚本开关分开。'
            elif i == 2 and p in ('T0080', 'T0086'):
                rule = '播放侧注册重复计时0/3，随后关2。'
            if not rule:
                rule = '播放侧战术指令 ' + _operations(rows, show)
        out.append([p, i, f'{rows[0].pc:X}', cell or '索引未列图', '、'.join(log['开']) or '未见',
                    '、'.join(log['关']) or '未见', mask or '初值FFFF', gate, rule])
    return out


def _code(root, image):
    _, calls, _ = _edges(root, image)
    # Direct calls and raw instructions with information absent in void exports.
    for path in [
        (0x46b760, 0x430400, 0x4305c0), (0x430400, 0x496e70, 0x43bb90),
        (0x430400, 0x496f10), (0x430400, 0x4551c0, 0x497720),
        (0x434850, 0x430c90), (0x4362e0, 0x430c90),
        (0x454cf0, 0x4ce8f0), (0x454cf0, 0x497aa0, 0x4977a0),
        (0x454cf0, 0x498310, 0x4977a0), (0x454cf0, 0x4563d0, 0x4977a0),
        (0x46b470, 0x4678c0, 0x455160), (0x4539b0, 0x455560, 0x4551c0),
        (0x4539b0, 0x455950, 0x4551c0), (0x4539b0, 0x455ec0, 0x455fb0, 0x4988d0),
        (0x498c40, 0x498be0, 0x455d40), (0x498a40, 0x4801e0, 0x480320),
        (0x48e2a0, 0x48f0b0, 0x475370), (0x479e40, 0x46ba10),
        (0x499280, 0x4569b0, 0x430980, 0x46a550), (0x499520, 0x434c40, 0x498fc0),
        (0x498e60, 0x47f9d0, 0x47fa40), (0x498f30, 0x4809a0),
        (0x4976e0, 0x4567b0), (0x458be0, 0x4998b0),
    ]:
        for src, dst in zip(path, path[1:]):
            _need(any(callee == dst for _, callee in calls[src]), f'{src:X} → {dst:X}')
    _expect(image, 0x454d86, 'b9287c7d00')
    _expect(image, 0x4977b8, 'c605080f7e0000')
    _need(0x7d7c28 + 0x92e0 == _word(image, 0x4977ba), 'VM alias')
    _expect(image, 0x455a0b, '0fbf440a02')
    _expect(image, 0x455a31, '0fbf5102')
    _expect(image, 0x455a4e, '8b4804 894a08')
    _expect(image, 0x4e288f, '0fbf02')
    _expect(image, 0x4e28d1, '0fbe01')
    _expect(image, 0x497615, '8a81a4000000')
    _expect(image, 0x497019, 'f7f9')
    _expect(image, 0x4992ac, 'b8ffff0000')
    _expect(image, 0x430d29, '0fbf01')
    _expect(image, 0x496edd, '0fbe548119')
    _expect(image, 0x496ef3, '0fbe548118')
    _expect(image, 0x496fa1, '668b54811a')
    _need(unpack_from('<f', image, 0x19e8bc)[0] == 38912, 'transition amount')
    return calls


def _subcommands(image, calls, usage):
    out = []
    for op, rules in _SUB.items():
        dispatch = 0x499560 if op == 136 else 0x4997d0
        for sub, (target, effect) in rules.items():
            branch = (_word(image, 0x499750 + _raw(image, 0x4997a8 + sub, 1)[0]*4)
                      if op == 136 else _word(image, 0x499887 + sub*4))
            pc, dst = min((pc, dst) for pc, dst in calls[dispatch] if pc >= branch)
            _need(dst == target, (op, sub))
            resume = '写回变量，状态0'
            if op == 136:
                jump = pc + 5
                if _raw(image, jump, 2) == b'\x83\xc4':
                    jump += 3
                end = jump
                if sub != 34:  # 34 falls through to 49973A.
                    data = _raw(image, jump, 5)
                    _need(data[0] in (0xeb, 0xe9), f'{jump:X}')
                    size = 2 if data[0] == 0xeb else 5
                    end = jump + size + int.from_bytes(data[1:size], 'little', signed=True)
                _need(end == (0x49973f if sub in (22, 23, 26) else 0x49973a), (op, sub, end))
                resume = ('4563D0阶段5' if sub == 26 else '498010或498310同格' if sub in (22, 23)
                          else '本次49973A清标志')
            rows = usage[op, sub]
            counts = Counter(key[1] for key, _ in rows)
            out.append([op, sub, counts[0], counts[1], f'{branch:X}', f'{dst:X}', effect, resume,
                        _reference(*rows[0])])
    return out


def _opcodes(image, db, calls, usage):
    out = []
    _need(set(_EFFECTS) == set(usage), 'opcode coverage')
    for op, effect in _EFFECTS.items():
        info = db[5][2][op]
        if op == 19:
            minimum, resume = 4, '终止'
        else:
            handler = int(info[3], 16)
            _need(any(dst == handler for _, dst in calls[0x4ce8f0]), info[3])
            # One 32-bit argument per getter or setter, except operators, branch
            # targets, the two-byte string index, and 148's skipped first word.
            arity = sum(dst in (0x4c1eb0, 0x4c1f40) for _, dst in calls[handler])
            minimum = {6: 20, 8: 20, 11: 8, 17: 6, 148: 16}.get(op, 4 + arity*4)
            if op >= 96:
                consumers = [dst for _, dst in calls[handler]
                             if dst not in (0x4c1eb0, 0x4c1f40, 0x56ce80)]
                if consumers:
                    _need(f'{consumers[0]:X}' in effect, (op, consumers))
            branch = int(info[2], 16)
            _need(branch == _word(image, 0x4d03cf + 4*(op-5)), op)
            _expect(image, branch, '6a')
            state = _raw(image, branch+1, 1)[0]
            if state == 4:
                resume = '状态4，' + {117: '497AA0', 118: '497AA0', 120: '498010或498310',
                                    136: '见子命令', 142: '498010或498310'}[op]
            elif info[-1]:
                _need(state == (3 if op == 24 else 1), ('wait', op))
                resume = '状态1，' + info[-1]
            else:
                _need(state == 0, ('state', op))
                resume = '状态0'
        records = usage[op]
        _need([sum(k[1] == g for k, r, ok in records) for g in (0, 1)] == list(info[8:10]), op)
        anomaly = sum(not ok for _, _, ok in records)
        short = sum(r.size < minimum for _, r, _ in records)
        _need(all(not ok or r.size == minimum for _, r, ok in records), ('size', op))
        key, r, _ = next((rec for rec in records if rec[2]), records[0])
        out.append([op, info[1] or '未列', info[3], *info[8:10], anomaly, minimum, short,
                    _reference(key, r), effect, resume if anomaly < len(records) else '仅异常段'])
    _need(sum(r[7] for r in out) == 139 and sum(r[7] > 0 for r in out) == 11, 'short instructions')
    return out


def vm_tables(root, image, db):
    calls = _code(root, image)
    scripts, paths = {}, {}
    usage, sub = defaultdict(list), defaultdict(list)
    expected = {tuple(row[:3]): row[3:] for row in db[7][2]}
    for key, start, rows in _load(root):
        offset, count, tail, ops = expected[key]
        good = rows[-1].op == 19
        _need((int(offset, 16), count, tail == '末尾 END', set(map(int, ops.split()))) ==
              (start, len(rows), good, {r.op for r in rows}), key)
        scripts[key] = rows
        if good:
            paths[key] = _paths(rows)
        for r in rows:
            usage[r.op].append((key, r, good))
            if r.op in _SUB:
                n = _operand(r.args[r.op == 146])
                _need(good and n in _SUB[r.op], (key, r.pc))
                sub[r.op, n].append((key, r))
            if r.op in (159, 160, 161, 163, 164, 165):
                _need(r.args[1] == 0x2000ffff, 'shared region')
            if r.op == 24 and good:
                _need(_operand(r.args[1]) in (1, 3), 'panel wait')
    _need(scripts.keys() == expected.keys() and len({key[0] for key in scripts}) == 45, 'corpus')
    _need(sum(len(scripts[k]) for k in paths) == 24072 and
          len({r.op for k in paths for r in scripts[k]}) == 57, 'regular segments')
    opcodes = _opcodes(image, db, calls, usage)
    subcommands = _subcommands(image, calls, sub)
    events = _events(root, db, scripts, paths)
    checks, timers = [], []
    for key, (check, show, gate) in paths.items():
        rows = scripts[key]
        _need((gate == '有条件') == (key in _CONDITIONAL), key)
        note = (_center_note(key, rows) if key in _FIXED_CENTER else
                _CONDITIONAL.get(key, '仅19' if len(rows) == 1 else ''))
        checks.append([*key, f'{rows[0].pc:X}', gate, _operations(rows, check),
                       _operations(rows, show) if gate != '否' else '不请求', note])
        for r in rows:
            if r.op in (124, 125) or (r.op == 136 and _operand(r.args[0]) == 28):
                stage = '两侧' if r.pc in check and r.pc in show else '预检' if r.pc in check else '播放'
                _need(r.pc in check or (r.pc in show and gate != '否'), 'timer branch')
                timers.append(_timing(key, r, stage, gate, paths))
    _need(Counter(r[4] for r in checks) == {'是': 256, '否': 95, '有条件': 4}, 'requests')
    _need(Counter(r[7] for r in timers) == {'单次脚本': 214, '重复脚本': 2, '延迟增援': 37},
          'timer classes')
    _need(len(events) == 61 and len(subcommands) == 21, 'coverage')
    return [
        ['战术实效', '编号 旧名提示 处理器 组0 组1 其中异常段 最少字节 短记录 示例 作用 续行',
         opcodes, [10],
         '45包两组共65种。355个末条19的段含24072条57种，另40段379条。最少字节按当前处理器读取的最远参数算，139条短记录全在异常段。'
         '旧名不能用于推断效果。偏移及地址十六进制。状态4等7D7C28+92E0即7E0F08归零，下一次分派先恢复状态0。'],
        ['战术子命令', '编号 子号 组0 组1 分支 入口 规则 恢复 示例', subcommands, [0, 7],
         '136经4997A8和499750查表，146查499887。只列457条136及190条146实际用到的子号。'
         '136先置工作标志，除22、23、26外由49973A当次调用4977A0清零，仍返回状态4。146不等待。'],
        ['脚本预检', '文件 组 段 首指令 请求播放 预检侧 播放侧 条件', checks, [0, 1, 4],
         '4551C0先由497720清请求和播放位。343段以167、8区分预检与重绑后的播放，另12段仅19。'
         '按8和11的目标遍历，后续条件保留双分支。请求按抵达19时最后的166计算，尚未写则0。'
         '两侧只列编号96–165，列有指令不等于一定执行。预检为否也可能写共享槽、派单位命令或另设计时。'
         'T0014、T0021、T0154随机写V5却判断V4，详见条件列。'],
        ['脚本计时', '文件 组 段 文件偏移 分支 请求播放 指令 类别 槽 倒数 目标', timers, [0, 4, 7],
         '四参数脚本登记和136.28延迟增援。V为局部变量。4539B0依次检查455560、455950、455EC0，每表另查脚本空闲和本表开关。'
         '三表各按槽升序，首个到期后停止本表扫描，后槽这次不减。重复表预检当前槽，执行与重装却取槽0，两条实包均登记槽0。'
         '仅统计直接登记，不含136.27内部另设的计时。'],
        ['场景事件', '文件 事件号 首指令 同号原格数 开启 关闭 掩码及来源 请求播放 条件及副作用', events, [0, 7],
         '按场景索引已列的地形分别计数，不假设同号地图配同号包。开关和掩码只列末条19段中的113和136.20，来源为组/段+文件偏移。'
         '496E70先查原号开关，再取映射号，496F10才检查映射号的阵营位。4305C0按原号0–31另计在场人数，不依赖这些开关。'
         '完整预检与写入样例见mechanism_vm7_probes.py，强制调用不证明自然可达。'],
    ]
