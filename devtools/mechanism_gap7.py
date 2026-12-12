"""Read-only scene census for summoning, regeneration and capture.

The page needs the original image, tactics data and existing REA index.
Run mechanism_gap7_probes.py separately to exercise the original x86 paths.
"""
from collections import Counter, defaultdict
from hashlib import sha256
from struct import unpack_from
from typing import NamedTuple

if __package__:
    from .mechanism_callbacks import _edges, _expect, _raw, _word
else:
    from mechanism_callbacks import _edges, _expect, _raw, _word


def _need(ok, where):
    if not ok:
        raise ValueError(f'Summon/capture evidence changed at {where}')


class Template(NamedTuple):
    address: int
    slot: int
    role: int
    job: int
    state: int
    side: int
    kind: int
    limit: int
    group: int
    interval: int


def _catalog(image):
    """Group only identical (array, length) pairs. Preserve all scene indices."""
    arrays = defaultdict(list)
    for scene in range(400):
        start = _word(image, 0x6a7f6c + scene*4)
        size = unpack_from('<h', image, 0x2a85ac + scene*2)[0]
        _need(0 <= size <= 250, scene)
        if size:
            arrays[start, size].append(scene)
    seen, groups, refs, blanks = set(), [], 0, set()
    for (base, size), scenes in arrays.items():
        roster = []
        for i in range(size):
            p = base + i*84
            seen.add(p)
            refs += len(scenes)
            row = _raw(image, p, 84)
            role, state, side, kind, limit, group = unpack_from('<H5B', row)
            if not role:
                _need(row == bytes(84), f'empty {p:X}')
                blanks.add(p)
                continue
            profile = 0x6f5088 + role*0x4a0 if role < 200 else 0x72ed88 + (role-200)*48
            job = unpack_from('<H', image, profile-0x400000 + (6 if role < 200 else 2))[0]
            _need(_word(image, profile) & 0xffff == role and 0 < job <= 1024, f'profile {p:X}')
            interval = unpack_from('<i', row, 0x34)[0]
            roster.append(Template(p, 249-i, role, job, state, side, kind, limit, group, interval))
        groups.append((scenes, roster))
    _need((len(groups), len(seen), refs, len(blanks)) == (104, 6376, 23629, 17), 'template census')
    return groups


def _peers(unit, roster):
    """Project 46E730 lists in ascending work-slot order, before any script."""
    others = [r for r in reversed(roster) if r.slot != unit.slot and
              (r.side, r.group) == (unit.side, unit.group)]
    active = [r for r in others if r.state == 1 and r.kind == 3]
    waiting = [r for r in others if r.state in (0, 2) and
               not (387 <= r.role <= 406 or 411 <= r.role <= 414)]
    quota = max(0, unit.limit-len(active)) if waiting else 0
    return active, waiting, quota


def _delay(role):
    _need(387 <= role <= 406, role)
    return 62 if role >= 405 else 37 if 393 <= role <= 398 else 72


def _rows(image):
    casters, reserves, by_address = [], [], {}
    refs = Counter()
    for scenes, roster in _catalog(image):
        aliases = '、'.join(map(str, scenes))
        for r in roster:
            head = [aliases, f'{r.address:X}', r.slot, r.role, r.job, r.state, r.side, r.group]
            if r.interval or r.kind == 2:
                active, waiting, quota = _peers(r, roster)
                refs['casters'] += len(scenes)
                label = ('间隔为零' if not r.interval else '上限为零' if not r.limit else
                         '非种类2' if r.kind != 2 else '种类2')
                # Neither counter is a prediction of successful placement.
                casters.append(head + [r.kind, r.interval, r.limit, len(active), len(waiting),
                                       '、'.join(str(w.slot) for w in waiting if w.kind != 3) or '无',
                                       quota, label])
            if r.kind == 3:
                refs['reserves'] += len(scenes)
                state = '直接转4' if r.limit == 0 else '不递减' if r.limit >= 99 else '每次减1'
                reserves.append(head + [r.limit, state, r.interval])
            if 387 <= r.role <= 406:
                refs['bases'] += len(scenes)
                # Scene 87 shares only two leading entries with 187/287/387.
                if r.address in by_address:
                    _need(by_address[r.address][1:8] == head[1:], 'base alias')
                    by_address[r.address][0] += '、' + aliases
                else:
                    by_address[r.address] = head + [900 if r.side < 4 else 600, _delay(r.role),
                                                    '绕过忙碌检查' if r.role >= 405 else '忙碌时保留命令',
                                                    28 if r.role >= 405 else 2]
    bases = list(by_address.values())
    _need((len(casters), len(reserves), len(bases)) == (275, 941, 421) and
          refs == dict(casters=1025, reserves=3554, bases=1526), 'table coverage')
    _need(Counter(r[-1] for r in casters) ==
          {'间隔为零': 5, '上限为零': 1, '非种类2': 5, '种类2': 264}, 'intervals')
    _need(Counter(r[-2] for r in reserves) ==
          {'不递减': 686, '每次减1': 249, '直接转4': 6}, 'regeneration')
    return casters, reserves, bases


def _mask(root):
    data = (root/'CROSS HERMIT/CROSS HERMIT/DATA/TACTICS/MAPCOM.BIN').read_bytes()
    _need(sha256(data).hexdigest() == 'ab98972c8a2d10cf70dd0bb795f2a0f17daaf874f168e7eb97b1c8cf4fe364ed',
          'MAPCOM.BIN')
    mask = data[344:344+121]
    _need(sum(bool(x) for x in mask) == 97, 'view 5')
    return mask


def _check_code(root, image):
    # Reuse the full REA index and independently check bytes that Ghidra's
    # void signatures hide, especially EAX and the *post*-placement limit.
    _, _, incoming = _edges(root, image)
    for fn, callers in {
        0x480480: [0x476dd0, 0x4776a0], 0x480740: [0x480480, 0x4807e0],
        0x4807e0: [0x47f1d0], 0x4da710: [0x4750b0], 0x48e790: [0x48e2a0],
        0x480a60: [0x475700], 0x480d00: [0x480a60, 0x480a60],
        0x48ef60: [0x48e2a0], 0x47a590: [0x475700, 0x475700],
        0x47f530: [0x47f450, 0x47f4b0], 0x47f6b0: [0x47f530],
    }.items():
        _need([src for _, src in incoming[fn]] == callers, f'callers of {fn:X}')
    _expect(image, 0x4dfcd5, '668b02 66894102')  # role -> record+2
    _expect(image, 0x4dfd21, '668b5102 6689500c')  # job -> record+C
    _expect(image, 0x480501, 'c7413400000000')
    _expect(image, 0x4807c1, '8bc1 2b45f8 eb02 33c0')
    _expect(image, 0x480966, '8b55ec 83c201 8955ec 8b45f0 3b45ec 7f05')
    _expect(image, 0x480e9c, '0fbe4c05d0 3bd1 7d10')
    _expect(image, 0x480be6, '837df804 7507 c745f8ffffffff')
    _expect(image, 0x48ef8d, 'e9fb000000')
    _expect(image, 0x48f08d, 'e943ffffff')
    _expect(image, 0x47a645, '0fbe9408408d6100')
    _need((0x42e7e8, 0x42e6c0) in incoming[0x498db0] and
          (0x498de0, 0x498db0) in incoming[0x47f4b0] and
          _word(image, 0x47f917+4*23) == 0x47f840, 'AI parameter route')
    _expect(image, 0x47f840, '8b4df8 8b5514 895120')
    _need([i+1 for i, x in enumerate(_raw(image, 0x469465, 25)) if not x] == [1, 12, 13, 25],
          'busy modes')
    _need(unpack_from('<dd', image, 0x1ca4d0) == (0.8, 1.2), 'view factors')
    _need(_raw(image, 0x595596, 2) == bytes([11, 11]), 'capture dimensions')
    _mask(root)


def gap_tables(root, image, db):
    """Return four append-only tables. All field offsets are hexadecimal."""
    _check_code(root, image)
    if db:
        op = next(r for r in db[5][2] if r[0] == 133)
        _need(op[1] == 'TACTENEMYEXITGROUP' and op[3] == '42E6C0' and sum(op[8:10]) == 150,
              'tactics opcode 133')
    casters, reserves, bases = _rows(image)
    actions = ' / '.join(' '.join('跳过' if x == 255 else str(x) for x in _raw(image, 0x618d40+5*i, 5))
                         for i in range(5))
    rules = [
        ['召唤', '4750B0 → 4DA710', '阵营至少4', '模板零基下标为249减工作槽号。自模板+14复制64字节到工作+2AC，+34间隔落入+2CC，+2E0计数清零。',
         '脚本133旧名提示退场。实际42E6C0经498DB0、47F4B0、47F530到47F6B0，按组改阵营4–15的AI。战术包150条均未选改间隔的参数23。'],
        ['召唤', '476DD0 / 4776A0 → 480480', '行为4阶段1且+2A7非零，或行为19推进后阶段非零',
         '前面的反应未接管时才检查。阵营0–3、角色号387–404或间隔零直接失败。其余每次加1，达到间隔先归零再试名额，通过请求行为24。',
         '空储备或已满也重等。次数不能换算为战斗帧。'],
        ['召唤', '46E730 → 480640 / 480540 → 480740', '同阵营、同组、异工作槽',
         '待命名单须有状态0或2且角色号不在387–406、411–414的对象。只有在场状态1且种类3才占名额。无候选返回0，否则从上限扣除已占名额，最低为0。',
         '种类看记录+96，上限看+97。返回名额可能多于候选。召唤者不必是种类2，候选也不必是种类3。'],
        ['召唤', '47F1D0 → 4807E0', '行为24',
         '置忙并准备180计数，切动作17，等工作+4完成，再切15并重算名额。按非在场名单顺序搜格，成功后调480040排4号命令，随后才判断次数。恢复倒数到期后解除忙碌，再请求2。',
         '若准备期间已满而仍有合格候选及落点，首个仍可排队。未证实自然发生。'],
        ['召唤', '4DDBB0 → 43D660', '用召唤者所在格和候选移动类型',
         '取记录+2C。工作+34状态46乘1.2取整、47置32。之后+14状态6再乘0.8取整，最后限0–32。每次召唤开始清临时落点，已选格不重复。',
         '范围随状态变。这里的46、47和6是状态号。'],
        ['出场', '48E2A0 → 48E790', '命令4',
         '已在场或忙碌返回0。4693B0将+7非零或行为1、12、13、25判为忙碌。移动类型4或落点仍可用才写格心、行为1及状态1。否则经47FCF0按范围5另找落点。',
         '排队本身不改状态。另找落点失败可触发断言。'],
        ['再生', '479F40', '状态3，排除阵营小于4且角色号1–45者，另排除角色号387–404',
         '种类3且+97非零才回填+16、+1C、+24并转状态2。1–98先减1，99以上保持。其余转状态4。',
         '1减到0的这次仍回填。状态2还需出场命令。'],
        ['占领', '475700 → 480A60 → 480D00', '角色号387–406，控制器+108B48为0、+108B34非零、工作+4FE非零',
         '从在场名单去掉自身和阵营7。43C1D0用绝对格差索引MAPCOM第5号掩码，11×11中97个非零。按阵营逐字节加票。',
         '不按距离圆或敌我关系推算，不另检查投票者角色号。'],
        ['占领', '480E75–480F2B', '从15到0按有符号字节严格择大',
         '最高正票平手取大编号。已有主人时还要严格超过主人。中立7接受任何合格候选，其他主人另拒绝4，不改选第二名。',
         '阵营票数127加1后按−128比较。仅边界试验。'],
        ['占领', '480A60 → 48E020', '计数与排队',
         '中立有候选即清零，无则不变。其他主人有候选减1，否则不足上限加1。归零时若单位队列没有命令14才排入，+6写候选。',
         '上限按主人0–3取900，其余600。已为零跳过，不重新计票。'],
        ['占领', '48EF60 → 47A590', '命令14，角色号387–406',
         '405、406绕过忙碌检查，其余忙时返回0。命令只写工作+500并请求行为21。阶段1按旧、新阵营相对本方关系选动作并清+0A，阶段2到阈值只进阶段3。阶段3才改属并重置计数。',
         '新阵营至少4还写策略2。角色号405、406请求28，其他请求2。同次475700末尾还能计票，重置到900可立即减至899。'],
        ['占领', '46AA40 / 618D40', '原关系为行，新关系为列',
         f'下标0指本方。其余查本方关系表，值0映到4，1–3原样。动作矩阵为 {actions}。',
         '跳过动作仍清计数、进入下一阶段。'],
    ]
    head = '场景槽 模板地址 工作槽 角色号 职业 初态 阵营 组 '
    return [
        ['召唤与占领', '机制 原版入口 触发条件 规则 边界', rules, [0],
         '工作指单位工作区，记录指战斗记录。偏移、地址为十六进制，数值和编号为十进制。隔离试验见 mechanism_gap7_probes.py。'],
        ['召唤模板', head+'种类 间隔 上限 在场种类3 候选数 非3候选工作槽 初始名额 分类', casters, [15, 5, 8],
         '275个独立模板覆盖1025次引用，纳入间隔非零或种类2者。按模板原值假设名单已重建。初始名额单算480740，不检查召唤者是否登场、间隔、AI、落点或脚本。'],
        ['储备再生', head+'再生值 死亡处理 召唤间隔', reserves, [9, 5],
         '941个种类3模板覆盖3554次引用。仅在符合479F40的状态3分支时按本表处理。再生值和召唤上限共用记录+97。'],
        ['占领模板', head+'计数上限 易手阈值 命令14 后续请求', bases, [9, 6, 10],
         '421个角色号387–406模板覆盖1526次引用。按地址合并重复场景，场景槽不表示可进入。易手阈值比较工作+0A，不含候选竞争、排队等待和阶段3写回。'],
    ]
