"""Trace status IDs 21 and 45 to record producers, copies and dispatch arguments."""
from collections import Counter, defaultdict
import gzip
import json
import re
from struct import pack, unpack_from

if __package__:
    from .mechanism_callbacks import _check, _edges, _expect, _indexed, _raw, _status_sources, _word
else:
    from mechanism_callbacks import _check, _edges, _expect, _indexed, _raw, _status_sources, _word


def _short(image, pc):
    return unpack_from('<h', image, pc - 0x400000)[0]


def _scene_sources(image):
    """Return one prediction per distinct template address. Keep zero rows unresolved."""
    _expect(image, 0x45356b, '8b0c856c7f6a00')
    _expect(image, 0x45357c, '0fbf0455ac856a00')
    _expect(image, 0x45360d, '6bc954')
    _expect(image, 0x4da608, '817d08c8000000 7c18 8b4508 2dc8000000 6bc030 0588ed7200')
    _expect(image, 0x4da643, '69d2a0040000 81c288506f00')
    _expect(image, 0x4da664, '668b5106 66895002')
    _expect(image, 0x4dfc41, '0fbf4802 c1e106 81c1882d6b00 894dfc 8b55fc 0fbf4218 6bc048 05c82d6c00')
    _expect(image, 0x4e04ab, '8b4d0c 8b55f8 8a421a 884145')
    attacks = []
    for job in range(1025):
        row = 0x6b2d88 + 64*job
        n = _short(image, row+0x18)
        _check(_short(image, row) == job and 0 <= n <= 1024, f'job {job}')
        attacks.append(n)
    effects = [image[0x2c2de2 + 72*n] for n in attacks]
    _check(len(set(attacks)) == 208 and not {21, 45}.intersection(effects), 'job effects')

    counts, predicted = Counter(), {}
    nonempty = 0
    for scene in range((0x6a85ac - 0x6a7f6c)//4):
        ptr = _word(image, 0x6a7f6c + 4*scene)
        size = _short(image, 0x6a85ac + 2*scene)
        _check(0 <= size <= 250, f'scene {scene}')
        nonempty += size > 0
        counts.update(ptr + 84*i for i in range(size))
    for ptr in sorted(counts):
        role = _short(image, ptr)
        if not role:
            _check(_raw(image, ptr, 84) == bytes(84), f'empty template {ptr:X}')
            predicted[ptr] = None
            continue
        profile = 0x6f5088 + role*0x4a0 if role < 200 else 0x72ed88 + (role-200)*48
        job = _short(image, profile + (6 if role < 200 else 2))
        _check(_short(image, profile) == role and 0 < job <= 1024, f'template {ptr:X}')
        predicted[ptr] = effects[job]
    empty = [ptr for ptr, effect in predicted.items() if effect is None]
    _check((nonempty, sum(counts.values()), len(predicted), len(empty),
            sum(counts[x] for x in empty)) == (380, 23629, 6376, 17, 67), 'template coverage')
    return predicted


def _presets(image):
    """Resolve the selected records after the outer scene test in 452CF0."""
    _expect(image, 0x452d0d, '0fbe058c447f00 85c0 7407')
    _expect(image, 0x452d29, '837de84c 7c10 837de850 7e08 837de862 7402')
    _expect(image, 0x452d53, '83e84c 8945e4 837de40a 776a 8b4de4 ff248d032f4500')
    _expect(image, 0x452e0d, '8a840aa4000000 83f804 7d09')
    selected = {}
    for scene in (76, 77, 78, 79, 80, 86, 98):
        pc = _word(image, 0x452f03+4*(scene-76)) if scene <= 86 else 0x452dc9
        _expect(image, pc, 'c745f4')
        _expect(image, pc+7, 'c745ec')
        ptr, size = _word(image, pc+3), _word(image, pc+10)
        rows = [_raw(image, ptr + 176*i, 176) for i in range(size)]
        _check(all(len(row) == 176 and row[0xa4] < 4 and not row[0x45] for row in rows),
               f'preset {scene}')
        if scene != 86:
            selected[scene] = rows
        else:
            _check(size == 80, 'excluded preset')
    _check(list(map(len, selected.values())) == [5, 8, 3, 4, 1, 12], 'preset counts')
    return selected


def _dispatch(root, image, exports, calls, incoming):
    slots = _indexed(image, exports)
    sources, effects = _status_sources(image, calls, incoming)
    _check(21 not in sources and sources[45] == ['48C3D0 直接'] and effects[46].count('45') == 1,
           'status argument vs attack ID')
    _expect(image, 0x48b306, '83e902 894df8 837df833 0f87f8020000')
    _expect(image, 0x48b31b, '8a9081b64800 ff249521b64800')
    _check([_word(image, 0x48b621 + 4*image[0x8b681+n-2]) for n in (20, 21, 45)] ==
           [0x48b60e, 0x48b60e, 0x48b517], 'effect dispatch')
    for pc, code in ((0x48991f, '8b8858020000 33d2 8a5145 52'), (0x48b049, '8b8858020000 33d2 8a5145 52'),
                     (0x48ad93, '8b9158020000 33c0 8a4245 50'), (0x48b183, '8b9158020000 33c0 8a4245 50')):
        _expect(image, pc, code)
    _check([pc for pc, _ in incoming[0x48b2e0]] ==
           [0x48992e, 0x48ada2, 0x48b058, 0x48b192, 0x49215e], 'effect call sites')
    report = json.loads(gzip.decompress((root/'analysis/game-mechanisms-rea-v5.json.gz').read_bytes()))
    _check(report['slots']['490180'] == [f'{pc:X}' for pc, _ in incoming[0x490180]] and
           report['callers']['490180'] == [f'{fn:X}' for _, fn in incoming[0x490180]] and
           report['slots']['618FB8'] == ['490252', '49027B'], 'v5 application cross-check')
    pointers = {}
    for site, base in ((0x49027b, 0x618fb8), (0x490afb, 0x6190d0), (0x4dfaf8, 0x738af8)):
        for status in (21, 45):
            if status in slots[site]:
                pointers[slots[site][status]] = base + status*4
    _check(len(pointers) == 5, 'callback slots')
    # Independent whole-image byte sweep, including unaligned positions and non-code bytes.
    targets = {0x48b2e0, 0x48c3d0, 0x48c850, 0x490180, *pointers}
    relative = defaultdict(list)
    for match in re.finditer(rb'[\xe8\xe9]', image):
        pc = match.start() + 0x400000
        if match.start()+5 <= len(image):
            dst = (pc + 5 + _word(image, pc+1)) & 0xffffffff
            if dst in targets:
                relative[dst].append((pc, match[0]))
    for fn in targets:
        _check(relative[fn] == [(pc, b'\xe8') for pc, _ in incoming[fn]], f'relative {fn:X}')
        key = pack('<I', fn)
        _check(image.count(key) == int(fn in pointers) and
               (fn not in pointers or image.find(key) + 0x400000 == pointers[fn]), f'pointer {fn:X}')

    opmap = json.loads((root/'analysis/ybc32_opmap.json').read_bytes())
    pending = {int(v[0], 16) for v in opmap.values()} | {0x4ce090, 0x4ce800}
    _check(len(pending) == 165, 'YBC roots')
    reach = set()
    while pending:
        src = pending.pop()
        reach.add(src)
        pending.update(dst for _, dst in calls[src] if dst not in reach)
    _check(len(reach) == 860 and reach <= set(exports) and
           reach.isdisjoint(targets | {0x4680b0, 0x4b93c0, 0x4dfc20, 0x4968b0, 0x448a30}),
           'YBC direct calls')
    # Look for literal stores even when the VM does not call a known helper.
    # Each range ends at the next v2 start. Treat every byte as a possible opcode.
    ends = dict(zip(exports, exports[1:]))
    for fn in reach:
        code = _raw(image, fn, ends[fn]-fn)
        _check(all(pack('<I', n) not in code for n in (0x7f455d, 0xd0e01, 0xd0c71)),
               f'YBC record offset {fn:X}')
        for match in re.finditer(rb'[\x88\xc6]', code):
            pc = fn + match.start()
            op, modrm = _raw(image, pc, 2)
            mode = modrm >> 6
            if mode not in (1, 2):
                continue
            ptr = pc + 2 + ((modrm & 7) == 4)  # optional SIB byte
            width = 1 if mode == 1 else 4
            offset = int.from_bytes(_raw(image, ptr, width), 'little')
            _check(offset != 0x45 and not (op == 0xc6 and offset in (0x14, 0x24, 0x34)
                                           and image[ptr+width-0x400000] in (21, 45)),
                   f'YBC candidate byte store {pc:X}')


def source_tables(root, image):
    exports, calls, incoming = _edges(root, image)
    _dispatch(root, image, exports, calls, incoming)
    scenes = Counter(_scene_sources(image).values())
    _check(scenes.pop(None) == 17 and scenes[20] == 112 and {21, 45}.isdisjoint(scenes),
           'template results')
    presets = _presets(image)
    items = [image[0x2d5140+56*i] for i in range(360) if 0x19 in _raw(image, 0x6d514d+56*i, 3)]
    _check((len(items), len(set(items))) == (20, 11) and {21, 45}.isdisjoint(items), 'items')
    for pc, encoding in (
        (0x4d84a1, '6a01 6a01 68e8507a00'), (0x4d75f1, 'b9b5c10000 f3a5'),
        (0x4d7660, '83f941 7d2d'), (0x4d7672, '8db410c4750100'),
        (0x4d767d, '69ffa0040000 81c7e8177e00 b928010000 f3a5'),
        (0x4d77aa, '81c7acc67b00 b928010000 f3a5'),
        (0x4d77be, 'be187c7f00 b9cc450000 f3a5'), (0x4d77d4, '68d4060300 68e8507a00'),
        (0x4b9366, '69c0a0040000 05e8177e00'), (0x4b937d, '69c9b0000000 81c118457f00'),
        (0x4ba3d3, '884145'), (0x4baa54, '884845'),
        (0x452832, '8a4845 83f97f 7e07 8b5508 c642457f'),
        (0x4e1103, '8a4845 83f97f 7e07 8b5508 c642457f'),
        (0x4516d5, '6a00'), (0x465a65, '6a00'), (0x4964bf, '807df802'),
        (0x49694d, '837df850'), (0x496965, '8db4118c000000'),
        (0x496975, '81c718457f00 b92c000000 f3a5'), (0x49698b, 'c680b0457f0000'),
        (0x448acb, '8db40a301c0000'), (0x448adb, '81c718457f00 b92c000000 f3a5'),
        (0x4533c0, '69c0b0000000 0518457f00'), (0x4533d8, '8d840abc0d0d00'),
        (0x46814a, '6820050000 6a00'), (0x46818f, '8d8c102c0c0d00 8b55f0 898a58020000'),
    ):
        _expect(image, pc, encoding)
    for pc in (0x473bb5, 0x473ea2, 0x473fe2):
        _expect(image, pc, '81c718457f00 b92c000000 f3a5')
    for fn, sites in (
        (0x4da450, [0x453616]), (0x4dfc20, [0x4da488]), (0x4e0a00, [0x4e08c3]),
        (0x4b9340, [0x44a76f, 0x4b930d]), (0x4b93c0, [0x4b69b8, 0x4b9398]),
        (0x496390, [0x4516e0, 0x465a6a]), (0x4968b0, [0x4964d4]),
        (0x4680b0, [0x4533f5, 0x45347c, 0x45362b]),
    ):
        _check([pc for pc, _ in incoming[fn]] == sorted(sites), f'calls {fn:X}')
    rows = [
        ['施加入口', '490180 · 48C850', '11 处直接调用，其中 1 处接 12 个上游',
         '未见传 21', '仅 48C3D0', '21 种施加实参，另 492C20 也转发 7。'
         '两个施加回调地址各仅在 618FB8 对应槽出现一次。'],
        ['效果编号', '48B2E0', '48992E、48ADA2、48B058、48B192 取战斗记录 +45，49215E 取攻击行 +1A',
         '48B60E 默认', '48B517 → 48C3D0', '45 直接尝试槽 2，仍有冲突、优先级检查。技能 45 的 +1A 是 46。'],
        ['学校存读', '4D7720 · 4D75A0', 'v7 档 +175C4 起 65 份 4A0 角色',
         '不直接恢复', '不直接恢复', '读入 7E17E8。角色区末端 7F4488，另一保存源从 7F7C18 起。'
         '中间的 7F4518 战备区与单位工作槽未见整块恢复。'],
        ['学生与联机本方', '4B92C0 / 44A6E0 → 4B9340 → 4B93C0', '物品 0–359，20 件标记，11 种效果',
         '未见', '未见', '4BAA54 以装备选择覆盖 4BA3D3 的初值。只按原表编号核算。'],
        ['场景单位', '453540 → 4DA450 → 4DFC20', '400 槽中 380 有计数，23,629 次引用',
         '未见', '未见', f'{sum(scenes.values()):,} 个非零模板按职业 +18 查攻击行 +1A。'
         f'职业表 0–1024 指向 208 个行号。{scenes[20]} 个模板取第 0 行得 20，同样走默认。'],
        ['全零模板', '7E11E0 起', '17 个地址，67 次引用', '未定', '未定',
         '镜像中没有角色号。按原字节转换会到 4E00B4 的断言调用，未认作有效单位。'],
        ['预设队伍', '452CF0', '、'.join(map(str, presets)), '全为 0', '全为 0',
         '7F448C 首字节须为 0。六组共 33 份 B0 记录。86 的 80 份记录也全为 0，但外层筛选不接受 86。'],
        ['跨场复制', '473AB0 · 473DC0', '整份 B0 记录回写 7F4518', '可保留', '可保留',
         '只在特定分支复制。沿用 +45，未复制单位工作区里的状态槽。'],
        ['联机队伍', '448A30 → 452130', '从 +1C30 复制 B0 记录', '可保留', '可保留',
         '452130 把大于 127 的值降至 127。这里只看已经在内存中的记录，未验证他方会发出这些值。'],
        ['原版回放', '496490 → 4968B0', '模式 2，回放头 +8C 起 80 份 B0 记录', '可保留', '可保留',
         '复制后清 +98。451670、4653D0 调 496390 均传 0，未见常规开启入口。'],
        ['建立工作槽', '452FC0 → 4680B0', '每单位 B0 记录另存，工作区 520 字节清零',
         '不能靠 +45 施加', '可分派', '工作区 +258 指向战斗记录。+14、+24、+34 为活动槽，和记录 +45 独立。'],
        ['脚本直接调用', '4CE8F0', '163 个处理地址及 19 号的两处特判', '未达', '未达',
         'REA v2 直接 CALL 共得 860 个地址（含起点）。各至下一入口前未见 88/C6 按 +45 写字节，'
         '也未见 C6 按 +14、+24、+34 写入 21/45。不排除排队、间接调用、宽写或别名。'],
    ]
    return [['状态入口', '路径 位置 输入或范围 状态21 状态45 证据与边界', rows, [],
             '状态号为十进制，地址与偏移为十六进制。可保留指来源已预填该字节时整条复制仍带该值。'
             '原镜像、REA v2 与 v5 交叉核对，另扫全镜像 E8/E9 相对目标及绝对指针。'
             '分段原指令验证见 mechanism_sources_probes.py。未发现常规游戏生成这两个状态的路径。']]
