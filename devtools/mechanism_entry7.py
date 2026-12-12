"""Cross-check the original WinMain, task registrations and request producers.

The offline report reads the pinned image and REA extracts. Run
python -B devtools/mechanism_entry7_probes.py to test the branch fixtures in
isolated x86. No emulator is imported by the report builder.
"""
from collections import defaultdict
import gzip
from hashlib import sha256
import json
import re
from struct import pack, unpack_from

IMAGE = '588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005'
BASE = 0x400000


def need(condition, note):
    if not condition:
        raise ValueError(f'Original task evidence changed at {note}')


def _check(image, address, encoding):
    data = bytes.fromhex(encoding)
    need(image[address-BASE:address-BASE+len(data)] == data, f'{address:X}')


def _incoming(image, targets):
    """Independent byte sweep including the blocks after REA's early cutoffs."""
    edges = defaultdict(list)
    for m in re.finditer(rb'[\xe8\xe9]', image[0x1000:0x192000]):
        pos = 0x1000 + m.start()
        dest = BASE + pos + 5 + unpack_from('<i', image, pos+1)[0]
        if dest in targets:
            need(image[pos] == 0xe8, f'unexpected tail transfer at {pos+BASE:X}')
            edges[dest].append(pos+BASE)
    for addr in targets:
        need(pack('<I', addr) not in image, f'unexpected absolute reference to {addr:X}')
    return edges


def _audit(root, image, db):
    labels = {int(row[0], 16): row for row in db[47][2]}
    rea = json.loads(gzip.decompress((root/'analysis/game-mechanisms-rea-v2.json.gz').read_bytes()))
    need(rea['image'] == sha256(image).hexdigest() == IMAGE, 'image')
    targets = set(labels) | {0x439e30, 0x4ce210, 0x4ce260, 0x4ce360, 0x4ce460, 0x4ce4b0,
                             0x4ce560, 0x4ce6e0, 0x4ce730, 0x450290, 0x49e1b0, 0x49e2b0}
    incoming = _incoming(image, targets)
    calls = defaultdict(list)
    for data in rea['entries'].values():
        for pc, target in data[4]:
            calls[int(target, 16)].append(int(pc, 16))
    # Seven save/load calls are past the first jump table in the v2 body.
    extra = [0x4d9e0e, 0x4d9e20, 0x4d9e32, 0x4d9e5c, 0x4d9e97, 0x4d9ea9, 0x4d9ebd]
    for dest in targets:
        expected = calls[dest] + (extra if dest == 0x439e30 else [])
        need(sorted(expected) == incoming[dest], f'REA and E8 {dest:X}')
    current = json.loads(gzip.decompress((root/'analysis/game-mechanisms-rea-v7.json.gz').read_bytes()))
    need(current['image'] == IMAGE, 'seventh REA image')
    run, = [r for r in current['runs'] if '439E30' in r['refs']]
    for dest in set(labels) | {0x439e30, 0x4ce210, 0x49e2b0}:
        pcs = run['refs'][f'{dest:X}']
        need(pcs == sorted(f'{pc:X}' for pc in calls[dest]), f'seventh REA references {dest:X}')
    need(len(run['parents']['439E30']) == 19 and '4D9D50' not in run['parents']['439E30']
         and run['refs']['7E0F04'] == ['4D1AE9', '4D1AFC']
         and run['refs']['5FF720'] == ['430109', '45143B', '45182D', '453DBC', '4544EC',
                                      '45450B', '45452A', '454546', '454562'], 'return sources')
    need({pc for pc in labels if not incoming[pc]} ==
         {0x459650, 0x461690, 0x462e70, 0x4d1640, 0x4d1730, 0x505e80}, 'registration callers')
    need(incoming[0x4d9f30] == [0x447eb6, 0x49e38e] and incoming[0x45a2c0] == [0x49e898], 'side entries')
    for dest, pcs in {
        0x450290: [0x49de66], 0x49e1b0: [0x49dfcc], 0x49e2b0: [0x49e053],
        0x4ce560: [0x4ce33e, 0x4ce43e, 0x4ce543], 0x4ce260: [0x4ce23a, 0x4ce70a],
        0x4ce360: [0x4c2318], 0x4ce460: [0x454a34, 0x455276], 0x4ce4b0: [0x4ce48e, 0x4ce75e],
        0x4ce6e0: [0x4c2258], 0x4ce730: [],
    }.items():
        need(incoming[dest] == pcs, f'upstream {dest:X}')
    for pc, encoding in {
        0x49de5c: '8b 45 10 50 8b 0d 00 4a 7a 00', 0x49e04a: '83 b9 d0 08 00 00 00 74',
        0x49e2dc: '83 39 01', 0x49e304: 'ff 24 8d d3 e4 49 00', 0x49e4b2: 'c7 02 00 00 00 00',
        0x49e418: '8b 88 08 11 00 00', 0x49e472: '81 c1 03 02 00 00',
        0x49e47c: '81 c2 03 01 00 00', 0x49e483: '68 e8 07 5a 00',
        0x4ce6bd: '74 0c 8b 4d fc 8b 55 0c 89 91 dc 92 00 00',
        0x4c230a: '6a 7f', 0x4ce6fd: '6a 7f', 0x4ce751: '6a 7f',
        0x454a29: '6a ff', 0x45526b: '6a ff',
        0x4517a1: '80 7d e8 01', 0x45182d: '83 3d 20 f7 5f 00 ff',
        0x453843: '66 a3 88 44 7f 00', 0x45448d: '81 fa ff 00 00 00',
        0x4e6c15: '81 7d 84 9e 45 00 00', 0x4e6c5f: '25 00 80 00 00',
        0x4fc076: '81 7d c4 00 5d 00 00', 0x45a703: 'eb a4',
    }.items():
        _check(image, pc, encoding)
    need(image[0x1a07e8:0x1a07fa] == b'data\\adv\\dat\\%s%s\0', 'request 24 format')
    for pc in (0x49e404, 0x49e4a5, 0x49f539, 0x4a165f, 0x4a73b1, 0x4be01a, 0x4c1c8c, 0x4c1ce2):
        need(pc in incoming[0x4ce210], f'load {pc:X}')
    publishers = defaultdict(list)
    loaders = defaultdict(list)
    for site, kind, value, note, _ in db[32][2]:
        pc = int(site, 16)
        if kind == '加载返回值':
            need(pc in incoming[0x4ce210], site)
            loaders[value].append(f'{note.split()[0]}@{site}')
        else:
            need(pc in incoming[0x439e30], site)
            if kind == '直接请求':
                _check(image, pc-11, f'6a {value:02x}')
                publishers[value].append(site)
            else:
                need(pc == 0x4d1b0b and value == '+92DC', site)
    need(len(incoming[0x439e30]) == 65 and sum(map(len, publishers.values())) == 64
         and len(incoming[0x4ce210]) == 8 and set(loaders) == {-1, 7, 8, 9, 18, 22}, 'requests')
    need(set(publishers) == set(range(18)) - {4, 5}, 'constant requests')
    return publishers, loaders


# Selector order, including the timeout value after the last rectangle.
# A nested page loops in the selector before the caller can publish a request.
TITLES = (
    ('标题', 0x45ecc0, 0x45edf0, 0x45efb0, 0x45f810, 0x60ceb0,
     (7, 13, '退出', 14, 3, '无请求', 0), {}),
    ('试玩一', 0x460410, 0x460520, 0x4606f0, 0x460f50, 0x60cf48,
     (7, 16, '退出', '子页', '子页', '子页', 0), {1: 80}),
    ('试玩二', 0x461a70, 0x461c00, 0x461e50, 0x4626b0, 0x60cff0,
     (16, 16, '退出', '子页', 16, 3, 0), {0: 78, 1: 79, 4: 9}),
    ('试玩三', 0x463250, 0x463450, 0x4636c0, 0x463f20, 0x60d098,
     (16, 16, '退出', '子页', 16, 3, 16, 16, 0), {0: 78, 1: 79, 4: 80, 6: 76, 7: 77}),
)


def rectangles(image, base, count):
    return [unpack_from('<4h', image, base-BASE+8*i) for i in range(count)]


def _titles(image):
    rows = []
    for title, outer, inner, read, hit, base, actions, scenes in TITLES:
        boxes = rectangles(image, base, len(actions)-1)
        for i, result in enumerate(actions):
            action = f'请求 {result}' if isinstance(result, int) else result
            if i == len(boxes):
                area, rule = '倒计时 0xE4C 递减至零', '回片头，不调演示任务'
            else:
                x, y, w, h = boxes[i]
                area = f'{x} < x < {x+w}，{y} < y < {y+h}'
                rule = ''
                if result == '子页':
                    rule = '内部显示后重新取选项。' + ('外层虽有请求 14，选项 3 未交给外层。' if i == 3 and title != '试玩一' else '')
                elif i == 2:
                    rule = '确认返回零才置 WinCon+8E0 为 1，取消回菜单'
                elif result == '无请求':
                    rule = '矩形与 45FA70 裁切表首项共用 60CED8。内层返回 5，外层无相应动作。'
                elif i in scenes:
                    rule = f'4DA860 装载场景 {scenes[i]}'
                elif result == 13:
                    rule = '先置 7E11A8 为 0'
            rows.append([title, i, area, action, rule, f'{hit:X} → {read:X} → {inner:X} → {outer:X}'])
    return rows


def save_exit(mode, result):
    if result == 0:
        return (1, 9, 9, 15, 1, None, None)[mode]
    if result == 1:
        return 9
    if result == 4:
        return (1, 1, 9, 15, None, 1, 1)[mode]
    return None


def _save():
    rows = []
    for mode in range(7):
        handler = ('4D7E80', '4D7E80', '4D8620', '4D8620', '跳过', '4D7E80', '4D7E80')[mode]
        outputs = []
        for result in range(5):
            req = save_exit(mode, result)
            outputs.append('置 AC=1' if result == 3 else '置 AC=0' if (mode, result) == (6, 0)
                           else '无请求' if req is None else f'请求 {req}')
        rows.append([mode, handler, *outputs])
    return rows


def _requests(db, publishers, loaders):
    gates = {
        0: '49DFCC 启动 49E1B0，49E284 首发 0。标题超时也发 0。片头结束发 1。',
        1: '片头、选项、Coming、联机、战术、编班和存读均有回标题分支。标题选项与超时分列。',
        2: '只见战术退出时场景 82 且 5FF720=-1。未见常规学校或初始联机装载 82。',
        3: '标题选项 4，另有试玩二、三选项 5。确认后发 1，随后尝试写 Option.bin。',
        6: '运行已载脚本。4D1B0B 转发 7E0F04，值 -1 时只清理。加载本身不发请求。',
        7: '标题或试玩一新局、编班末周、总战果默认分支、CH003 返回。加载 CH001 后发 6。',
        8: 'CH001 返回或编班菜单回职务室。7A4E62=0 时置 1，加载 CH002 后发 6，否则发 9。',
        9: '依次登记编班与个人。4A7C40 返回 1/2→13、3→8、7→1、8→10。8 且 15/5 经 49EE30 改发 7。',
        10: '编班出击、单场战果或未见上游的 TactRet。进度等于总数发 12，否则推进并发 16。',
        11: '战术普通结算，或联机且 7F4504 非零。清理后发 10。特殊战果另表。',
        12: '准备进度等于总数。单机加载 CH003 并发 6。联机看 7F4505，零发 15，非零设模式 3 发 13。',
        13: '标题读档、编班存读、联机总战果。另有 447EB6 绕过请求直接登记模式 6。返回矩阵另列。',
        14: '标题选项 3，链 1 参数 0。试玩二、三外层有同值，但 3 被各自子页截留。',
        15: '战术、总战果、存读回联机。链 1 参数 1，强制从 +1A50=10 开始。',
        16: '准备、联机阶段 4、试玩选图或战术连战。不同退出优先级见特殊战果。',
        17: '排除退出确认后，战术场景 76、77、79 直接进入。场景 82 还要 5FF720≠-1。结束发 1。',
        18: '只见 15/4 单机总战果为 CH003 预置返回 18，须等脚本结束转发。片尾结束发 9。',
        20: '经 49E880 转登记测试循环。未见初始发布者。',
        22: 'MENU001 加载时回填 22。脚本退出可自返，不能据此认定有首发。',
        23: '演示循环结束会重播。标题超时发 0。未见 23 的初始发布者。',
        24: '用命令行拆出的文件名和扩展名拼 ADV 路径，返回 -1。传入命令行本身不发布 24。',
    }
    rows = []
    for n, pc, _, _, name in db[22][2]:
        origin = '启动及常量' if n == 0 else '常量' if publishers[n] else '脚本转发' if n == 18 else '只见自返' if n == 22 else '未见首发'
        rows.append([n, name, origin, ' '.join(publishers[n]), '、'.join(loaders[n]), pc,
                     gates.get(n, '49E4AF 共用出口只清待处理。没有任务登记。')])
    return rows


def _battle():
    return [
        ['退出顺序', '1', '任务 +31=1', '发 1，绕过后续场景与模式判断',
         '453D00 在 +30=1 且 4586D0 返回 2 时置位，并写 5FF720=-1。', '451798 / 4517D6'],
        ['退出顺序', '2', '场景 76、77、79', '发 17', '先减 76 查七项表。场景 81 用普通出口。', '4517FC / 451823'],
        ['退出顺序', '2', '场景 78、80', '发 1', '无须先走单场战果。', '45180E'],
        ['退出顺序', '2', '场景 82', '5FF720=-1 发 2，否则发 17',
         '用的是 7F4488 回读号。构造函数 451170 写 -1，阶段 16 可改写。', '45182D / 451841 / 451853'],
        ['退出顺序', '3', '7F448A 非零且不等于 -1', '4536C0 成功发 16', '否则走下行。零直接看模式。', '451892 / 4518BA'],
        ['退出顺序', '3', '7F448A=-1 或续战失败', '先累加再汇总，继续看模式',
         '453890 顺序调用 4DAB50、4DAE70。传给 473DC0 的汇总标志从 0 改为 1。', '45187E / 45189E'],
        ['退出顺序', '4', '7F4491 非零', '7F4504 为零发 15，否则 473DC0 后发 11',
         '448A30 写联机位，7F4504 取选图槽首字节。4DAAE0 虽传入场景号却只读这个字节。总战果另看 7F4505。',
         '456B20 / 448C34 / 4518EF / 451913'],
        ['退出顺序', '4', '7F4491 为零', '场景 45 且 +174 为 4 或 5 发 1，否则发 11',
         '优先级低于续战与联机。+174 是工作体读出的结果类型。', '451924 / 451951 / 451963'],
        ['战果演出', '阶段 16', '7A4184 累加后达到 255，+174 为 0 至 5',
         '类型 0 再推进一阶段。1 至 5 调 4998B0，参数 2 至 6，5FF720 依次写 0、1、1、2、2。',
         '场景 45 类型 4、5 还会追加参数 12。隔离时固定步长为 1，拦截演出。', '454470 / 4544C1 / 4545DF / 4545F1'],
        ['续战', '门槛', '遍历 7F448D 个单位', '至少一个指针指向的 +0F 为 1，且任务 +2E884 非零',
         '指针位于任务 +80ED4，间距 520h。若 7F4491、7F4504 和 430F60 返回值均非零，仍拒绝。探针指定最后一项。',
         '4536F6 / 453746 / 45377F'],
        ['续战', '通过', '累加后复制每个 B0h 字节记录', '任务 +D0DBC → 7F4518，各记录 +9D 至 +A3 重置为 0、0、2、0、0、0、0',
         '4DA8A0(后继,0) 保留累计区，再置 7F448C=1，恢复人数及联机位。4DA860 首次加载参数为 1，另清 29Ah 字节。',
         '45378F / 4537DE / 453853 / 4DAB10'],
        ['连战计分', '每场', '7F450C 为 0 至 5', '权重 0、10、7、5、1、0 加到 80968A，上限 32767。场数 8093F8 加 1。',
         '7F4510 取最大，7F4512 累加上限 32767，7F44BE 起 16 字节按位或。', '4DAB50 / 4DAE3C'],
        ['连战计分', '每人', '7F4518 每条记录末尾 +A8、+AA、+AC、+AE',
         '前三项有符号短整数累加，上限 32767。末项有符号字节累加，上限 127。',
         '累计到 8093FA 起每人 8 字节。汇总再写回。仅见上界比较。', '4DAB50 / 4DAE70'],
        ['连战计分', '汇总', '总权重整除场数', '商 ≥10、≥7、≥5、≥1、其余，按顺序写评级 1 至 5',
         '回写 7F450C。两场输入 0 至 5 的 36 种有序组合均核过，含累计上限、最大值和位图。', '4DAF40 / 4DAE70'],
    ]


def _tasks(db):
    notes = {
        '42FF40': ('17', '4300C0 按 5FF720=0 选图 1，否则图 2。+34 每步加 180h 至 FF00h，430330 取高字节作透明度。等输入对象 +1990 位 0 后递减至零。',
                   '等待完成后发 1。探针给定输入位与结束信号，跳过绘制。'),
        '444330': ('14、15', '+1A50 为 0→444820，1→444960，5→444A90，6→444E60，7/8→445150/446780。9 先调 444960 再走 10。10 按 4478E0 返回 0/1/2 改为 6/11/3。',
                   '11 经 448650 改 4 或 2。4 发 16，2 淡出后同 3 发 1。447D00 还可用 4D9A80 设存读模式 6，直接登记 4D9F30。探针给定会话返回值。'),
        '44D560': ('3', '44D730 经 44D810 进状态 3。44DAD0 检查输入对象 +199C 位 0。确认区域 406<x<617、432<y<458，三行各十档。',
                   '44D5B0 更新三档。44D7EC 请求 1 后，4E3070 尝试写 40 字节。4E2F50 只接受长度 40、三个有符号档位均在 0 至 9 的输入。隔离时替代文件与音频。'),
        '4598C0': ('无直接来调', '459930 初始化后循环等 459A00 非零。', '给定完成信号后 45990E 发 10。与请求 11 的 4BD660 分开。'),
        '45A5E0': ('20', '经 49E880 转调登记。45A648 读测试图，成功路径反复以 (100+2i,100+2i) 调 4079C0，i=0 至 99。',
                   '每轮 422360 等待，45A703 跳回 45A6A9。隔离只跑一轮，未见下一请求。'),
        '460300': ('2', '460520 在选项 3、4、5 显示子页后回选。0 发 7，1 装载场景 80 发 16。', '场景 80 退出发 1。进入此标题本身要先满足场景 82 的返回条件。'),
        '461940': ('无直接来调', '461C00 在选项 3 留在子页流程。选项 4 对应 461B39 写 80 后又写 9，实际装载 9。', '另有场景 78、79。未验证玩家能启动这个标题。'),
        '463120': ('无直接来调', '463450 在选项 3 留在子页流程。选项 6、7 装载 76、77。', '另有场景 78、79、80。超时编号 8 发 0。'),
        '4E3AE0': ('23', '+32 阶段 17 在计数等于 459Eh 时转 100，100 回 4E3B78 重播。',
                   '4E6C59 检查输入对象 +1950 的 8000h 位。命中时清理并置 WinCon+8E0=1，不发标题请求。探针从计数边界和退出段启动。'),
        '4FB430': ('18', '+31 阶段 4 在计数等于 5D00h 时转 100。100 等待并清理音频及十个对象，4FC121 发 9。',
                   '仅验证计数门槛与请求顺序。结局选择和播放时长另核。'),
        '5060B0': ('无直接来调', '5060B0 至 5060D3 仅建栈、保存 this 并返回。', '无调用，无请求。不能将相邻的 5060E0 视作此工作体的一部分。'),
    }
    candidates = [r for r in db[58][2] if r[4] == '未见']
    need(len(candidates) == 11 and {r[2] for r in candidates} == notes.keys(), 'sixth inventory tasks')
    return [[r[1], r[2], *notes[r[2]]] for r in candidates]


def _volumes(image):
    music, effect, voice = [unpack_from('<10i', image, a-BASE) for a in (0x738c18, 0x738c40, 0x738c68)]
    rows = []
    for i in range(10):
        x, _, width, _ = rectangles(image, 0x6067b8, 10)[i]
        rows.append([i, f'{312+x} < x < {312+x+width}', music[i], effect[i], music[i], voice[i],
                     '相同' if music[i] == voice[i] else '不同'])
    return rows


def entry_tables(root, image, db):
    publishers, loaders = _audit(root, image, db)
    return [
        ['请求来源', '请求 名称 发布类型 常量调用点 载入时预置返回 分派 条件与后继', _requests(db, publishers, loaders), [2],
         '启动只发 0。49E2B0 仅在 WinCon+2C=1 时消费 +30，然后清 +2C。超界也清。64 个常量调用点和 1 个变量调用点中，REA 二版主体与七版交叉引用均缺 4D9D50 的 7 处，已逐一核字节和隔离分派。127 保留旧返回，-1 禁止转发。22、24 均缺已知首发。'],
        ['标题判定', '标题 选项 命中范围或计时 结果 条件 判定到外层', _titles(image), [0, 3],
         '按 1024×768 原坐标判定严格内点。四套标题共 26 个矩形，每个核两内点及四边，再给定输入位检验外层。子页停在显示调用前。超时从倒计时最后一步核对。退出确认返回值由探针给定。'],
        ['存读出口', '模式 界面 结果0 结果1 结果2 结果3 结果4', _save(), [1],
         '4D9D50 读 7E11A8 模式与 7E11AA 结果。35 个组合均给定两字段并跳过界面，不能推定界面会产生全部组合。AC 指 7E11AC，未发请求。末尾清 7E11AE。'],
        ['特殊战果', '阶段 优先或步骤 条件 结果 字段与限制 位置', _battle(), [0],
         '451670 的退出段从 451798 开始，自上而下首个请求生效。地址与字段偏移用十六进制，场景、请求、评级为十进制。61 次隔离退出与 12 次阶段 16 调用，未播放演出。'],
        ['任务补查', '任务 工作体 请求或登记情况 条件 后继与边界', _tasks(db), [2],
         '固定第六版没有原生工作体支持的 11 项。主代码扫描 E8、E9 及全映像绝对同值，未见 6 个登记入口的直接上游，另两处为 4D1640、4D1730。隔离执行不代表原生可达。'],
        ['音量分档', '档位 横向开区间 音乐 音效 语音试听 语音确认 语音比较', _volumes(image), [6],
         '三行纵向开区间依次为 (338,360)、(368,390)、(398,420)。确认写 80933C、809340、809344。44DCE8 试听用 4E2EC0 的音乐表 738C18，4E2E85 确认用 4E2F20 的语音表 738C68。音效用 738C40。列出传入值，未测实际声压。'],
    ]
