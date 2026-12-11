"""Source-only supplements for the mechanism inventory. No gameplay implementation."""
from collections import Counter, defaultdict
from hashlib import sha256
import json
import re
from struct import unpack_from


def need(ok, where):
    if not ok:
        raise ValueError(str(where))


def u32(data, offset):
    return unpack_from('<I', data, offset)[0]


def file_refs(data):
    """YBC resource rows are 48 bytes. Keep only file identifiers."""
    a, b = unpack_from('<II', data, 8)
    need((b-a) % 48 == 0, 'unaligned resource block')
    return [data[i:i+48].split(b'\0')[0].split(b'\\')[-1].decode('ascii').upper()
            for i in range(a, b, 48)]


def calendar_path(data, month, week, commands):
    # Follow only the constrained CH001..003 dispatch prefix. Do not treat
    # transitions out of the calendar scripts as execution of their children.
    rows = {pos:(op, step) for pos, op, step in commands(data, 0, len(data))}
    base = u32(data, 4)
    resources, variables, visited, effects = file_refs(data), {}, set(), []
    pos = base
    while True:
        need(pos not in visited, 'unexpected loop in calendar prefix')
        visited.add(pos)
        op, size = rows[pos]
        target = pos + size
        if op == 90:
            dest, field = unpack_from('<II', data, pos+4)
            need(dest in (0,1) and field in (0x20000000,0x20000001), 'calendar fields')
            variables[dest] = (month,week)[field & 1]
        elif op == 8:
            slot, value, jump = unpack_from('<III', data, pos+8)
            need(data[pos+4] == 1 and value >> 28 == 2, 'calendar comparison')
            if variables[slot] == (value & 0xfffffff):
                target = base + jump
        elif op == 11:
            target = base + u32(data, pos+4)
        elif op in (144,145):
            role = u32(data, pos+4)
            need(role >> 28 == 2, 'calendar role')
            effects.append(('加入' if op == 144 else '离开') + str(role & 0xfffffff))
        elif op in (15,172,19):
            if op != 19:
                effects.append(resources[unpack_from('<H', data, pos+4)[0]][7:-4])
            return ('、'.join(effects) or '直接结束', f'{pos:X}')
        else:
            need(op in {12,13,56,67,69,74,91,151}, ('calendar prefix', op))
        pos = target


def scripts(data_dir, commands, segments, image, db):
    roots = {'CH001':'49F4E0', 'CH002':'4A1570', 'CH003':'4C1AA0',
             'MENU001':'49E2B0', 'MM001':'4A6F90', 'MVP':'4BDAC0', 'MAPPOS0401':'49F6C0', 'WORDS':'49F6C0',
             'TACTICSEXP':'4A5A60','LECTUREEXP':'4A5A60', 'KSCAPABILITYUP':'4B5600',
             'ITEMEXP':'4B5600','SKILLEXP':'4B5600','JOBEXP':'4B5600'}
    assets = {p.stem:p for p in data_dir.rglob('*.YBC') if p.parent.name != 'BIG5'}
    links, callers, issues = defaultdict(list), defaultdict(list), []
    # Native literal path, script material reference, and execution are distinct.
    for name, path in sorted(assets.items()):
        if path.parent.name == 'YSTEXT':
            continue
        data = path.read_bytes()
        strings = file_refs(data)
        for offset, op, size in commands(data, 0, len(data)):
            if op not in (15,172):
                continue
            target = strings[unpack_from('<H', data, offset+4)[0]]
            if not target.endswith('.YBC') or target[:-4] not in assets:
                issues.append((name,offset,target))
                continue
            links[name].append(target[:-4])
            callers[target[:-4]].append(f'{name}+{offset:X}')
    need(issues == [('MAP',168,'SHITUMU.YBC')], issues[:3])
    # Prefer a non-menu route even when MENU001 reaches the file sooner.
    routes = {}
    for queue in ([k for k in roots if k!='MENU001'], ['MENU001']):
        routes.update({k:k for k in queue})
        for name in queue:
            for target in links[name]:
                if target not in routes:
                    routes[target] = routes[name]+' → '+target
                    queue.append(target)
    need(sum(k.startswith('CHAPTER') and path.startswith('MENU001')
             for k,path in routes.items())==21,'menu chapter references')
    need(set(assets)-set(routes)=={'HATUBAI','MAP','FUNCTIONEXP'},'review script roots')
    files = []
    for name, p in sorted(assets.items()):
        kind = ('资料池' if p.parent.name == 'YSTEXT' and name in roots else
                '原生直载' if name in roots else '菜单链' if routes.get(name,'').startswith('MENU001') else '路径有引用' if name in routes else '未连到根')
        files.append([name, p.relative_to(data_dir).parts[0], kind, roots.get(name,''),
                      '、'.join(callers[name]), routes.get(name,'') if name != 'MAP' else 'MAP+A8 → SHITUMU.YBC（目标文件未见）'])
    print('YBC graph', Counter(r[2] for r in files), 'unlinked',
          [r[0] for r in files if r[2]=='未连到根'], 'edges', sum(map(len,links.values())))
    clock = []
    for m in range(4,16):
        for w in range(1,6):
            parts = [calendar_path(assets[k].read_bytes(),m,w,commands)
                     for k in ('CH001','CH002','CH003')]
            clock.append([f'{m}/{w}',*(a for a,_ in parts),' / '.join(b for _,b in parts)])
    need(clock[2][1]=='012' and clock[12][3]=='离开117' and clock[-1][3]=='097', 'calendar')
    need(unpack_from('<HHI',assets['CHAPTER012'].read_bytes(),0x14)==(144,8,0x20000075),
         'teacher 117 join')
    r = assets['CHAPTER097'].read_bytes()
    need(callers['CHAPTER097L']==['CHAPTER097+B30'] and
         unpack_from('<HH',r,1984)[0]==171, '097 selector')
    branches = [(u32(r,pos+12) & 0xfffffff,20+u32(r,pos+16)) for pos,op,n in commands(r,0,len(r))
                if 1992 <= pos <= 2212 and op == 8 and r[pos+4]==1]
    need(branches[-1]==(12,2814) and [v for v,_ in branches]==list(range(1,13)), 'ending checks')
    # Validate file table slots for all indexed scenes and leave orphan files visible.
    files_by_scene = defaultdict(list)
    for row in db[3][2]:
        slot = u32(image, 0x20bc78+4*row[0])-0x400000
        raw = image[slot:slot+24].split(b'\0')[0]
        need(re.fullmatch(rb't[0-9x]{4}\.bin', raw, re.I), ('script pointer',row[0]))
        name = raw.decode().upper().split('.')[0]
        row.append(name if (data_dir/f'TACTICS/SCRIPT/{name}.BIN').exists() else name+' 未见文件')
        files_by_scene[name].append(row[0])
    db[3][1] += ' 脚本表'
    db[3][4] += ' 60BC78 以场景号取脚本名。存在表项不保证实际装载。'
    anomalies, groups = [], defaultdict(list)
    modern = {}
    for path in sorted((data_dir/'TACTICS/SCRIPT').glob('*.BIN')):
        raw = path.read_bytes()
        for g,i,start,end in segments(raw):
            seq = list(commands(raw,start,end))
            if g == 1:
                groups[path.stem].append(i)
            if path.stem=='T0080' and g==1 and i in (2,3):
                modern[i] = [(o, raw[p+2:p+n]) for p,o,n in seq]
            if seq[-1][1] == 19:
                continue
            jumps = [seq[0][0]+u32(raw,pc+4) for pc,op,n in seq if op==11]
            end8 = [f'{pc:X}' for pc,op,n in seq if op==19 and n==8]
            short = [f'{pc:X}' for pc,op,n in seq if op==30 and n==12]
            pair = ''
            if short and g==0:
                need([op for _,op,_ in seq[:6]]==[96,8,100,11,55,19] and
                     u32(raw,seq[1][0]+16)==seq[4][0]-seq[0][0] and
                     jumps==[seq[-1][0]],'short 30 entry')
            if short:
                need([(u32(raw,int(p,16)+4),u32(raw,int(p,16)+8)) for p in short]==
                     [(0x20000007,0x2000001e),(0x20000008,0x2000001e)],short)
            if g==1 and i in (2,3):
                # Compare 26 records without normalizing lengths or payloads.
                for (p,o,n),(other,tail) in zip(seq[4:30],modern[i][4:30],strict=True):
                    need(raw[p+2:p+n]==tail and other==(o if o<19 else o+1),
                         ('paired variant',path.stem,i,p))
                pair = f'T0080 组1段{i}，26条同参数'
            address = {96:'42C720',129:'42E240',137:'42EBC0',148:'4D0FB0'}[seq[0][1]]
            anomalies.append([path.stem,g,i,len(seq),seq[-1][1],f'{seq[-1][0]:X}',
                              ' '.join(end8),' '.join(short),
                              '单条' if len(seq)==1 else '直跳末条' if seq[-1][0] in jumps else '待查',address,pair])
    need(len(anomalies)==40 and sum(bool(a[6]) for a in anomalies)==9 and
         Counter(a[8] for a in anomalies)=={'单条':30,'直跳末条':10}, 'script tails')
    tactical = [[p.stem, ' '.join(map(str,files_by_scene[p.stem])),
                 ' '.join(map(str,groups[p.stem])), '有事件子段' if groups[p.stem] else '无事件子段']
                for p in sorted((data_dir/'TACTICS/SCRIPT').glob('*.BIN'))]
    need(sum(len(r[7].split()) for r in anomalies)==18 and
         sum(len(r[7].split()) for r in anomalies if r[1]==0)==6, 'short 30')
    need(sum(map(len,groups.values()))==61, 'event group')
    print('tactical',Counter(r[-1] for r in tactical),Counter(r[8] for r in anomalies))
    return [
        ['周历', '月/周 CH001新周 CH002返校 CH003结算后 脚本出口偏移', clock, [],
         '60 个日期分别代入三支调度器。列出首次替换章节或结束前的成员操作。三列为独立输入，实际日期须由外层调用确定。'],
        ['脚本来源', '脚本 目录 来源 原生函数 上游脚本与偏移 优先非菜单路径', files, [2,1],
         '从原生加载字面量出发，追 15、172 的静态文件边。MENU001 由请求 22 载入，单列仅经它可达的路径。分支条件未必成立，097L 即反例。YSTEXT 的 8 条直载路径仅标成资料池。'],
        ['战术包', '脚本 已索引场景 组1子段 入口', tactical, [3],
         '430400 在移动跨格、事件号变化且阵营掩码允许时预检组 1。场景由索引中的 126 个编号反查，空项不代表安装包无引用。'],
        ['异常段', '脚本 组 子段 记录数 末号 末偏移 19长8的偏移 30长12的偏移 结构 首处理器 同构段', anomalies, [0,8],
         '偏移均为文件内十六进制。直跳末条表示发现一条 11 的目标指向最后记录。异常变体不套用现行指令语义。'],
    ]


# Names describe the observed writes, including UI state whose visible caption
# is unknown. Do not infer names from the order of labels in decompiled text.
MENU = [
    (0,0,'7D6A26 为 1 时确认并切到状态 14，否则只反馈'),
    (1,5,'有教师时设对应班活动 0'),
    (6,10,'有教师时设活动 1，必修门开则改回 0'),
    (11,13,'选择类别 0–2，调用 4A8BF0 并写 7D57DA'),
    (14,17,'调整 7D57DB，上界 7D57DC'),
    (18,20,'直接退出该分支'),
    (21,24,'调整 7D58AC，上界 7D58AE'),
    (25,29,'切换对应班活动。无教师置 1，有教师且必修置 0'),
    (30,31,'非必修的冒险班写 7D5984'),
    (32,35,'冒险班写 7D5982 为 0–3'),
    (36,39,'按 7AAB08 调整 7D6300 数组'),
    (40,43,'冒险班调 4D6230'),
    (44,46,'非必修授课班选择类别 0–2，写 7D598A'),
    (47,50,'非必修授课班按类别调整 7D6A1A 数组'),
    (51,54,'非必修授课班调 4D6230'),
]
PAGES = {14:0x4a461e,21:0x4a462e,36:0x4a463e,40:0x4a464e,47:0x4a465e,51:0x4a466e}


def domains(image):
    menu, nets, skills, statuses = [], [], [], []
    for j,(lo,hi,label) in enumerate(MENU):
        for code in range(lo,hi+1):
            selector = image[0xa45e7+code]
            need(selector==j, ('menu jump',code))
            primary = u32(image,0xa45ab+4*selector)
            second, detail = '', ''
            if lo in PAGES:
                second = f'{u32(image,PAGES[lo]-0x400000+(code-lo)*4):X}'
                detail = ['首页','上一页','下一页','末页'][code-lo]
            menu.append([code,f'{primary:X}',second,label,detail])
    for i in range(128):
        mode,scene,name,flag,limit = unpack_from('<HHHBB',image,0x1ffcb0+i*8)
        nets.append([i,mode,scene,name,flag,limit])
    for i in range(1,100):
        _,hit,_,_,power,spread,kind = unpack_from('7B',image,0x2d4e58+7*i)
        fx = unpack_from('<H',image,0x211538+16*i+12)[0]
        command = ('通用表' if i in (11,20,29,31,57,59) else
                   '一月分支' if i in (2,48,55,75) else '未列入该组')
        skills.append([i,image[0x2c2dc8+72*i+5],hit,power,spread,kind,fx,command])
    for i in range((0x6190d0-0x618fb8)//4):
        p = 0x2f4088+16*i
        need(u32(image,p)&65535 in (0,i), ('status',i))
        targets = [u32(image,base-0x400000+4*i) for base in (0x618fb8,0x6190d0,0x738af8)]
        need(all(x==0 or 0x400000<x<0x600000 for x in targets), ('callback',i))
        statuses.append([i,image[p+3],' '.join(str(x) for x in image[p+7:p+13] if x),
                         *(f'{x:X}' if x else '' for x in targets)])
    need(statuses[11][5]=='4DEAF0' and statuses[50][2]=='14', 'status linkage')
    return [
        ['校务菜单','编号 主跳转 子跳转 实际写入 操作',menu,[4],
         '4A3CA0 主表的 55 个编号和 6 个四向子表。翻页指索引归零、减一、加一、置上界，画面名称另核。'],
        ['联机选图','槽 模式 场景 名称号 字节6 字节7',nets,[1,2],
         '44C200 在 5FFCB0 以 8 字节寻址，44C2C0 用名称号取说明，44AD50 另读末字节。重复记录不能直接计作可选地图。'],
        ['技能模式','编号 主表加5 命中 威力 浮动 效果 命中特效 施放入口',skills,[7,5],
         '482B50 的 1–99 号范围。6D4E58 每行 7 字节，模式为原始值，255 不作转换。施放列仅按本次出击命令集合，不能据此认定其余全是缺失技能。'],
        ['状态回调','索引 优先级 冲突号 施加回调 更新回调 数值回调',statuses,[],
         '按两张相邻指针表间距列出 70 槽。空位保留，未推定每个编号均可用。6F4088 每行 16 字节，三列回调表为 618FB8、6190D0、738AF8。'],
    ]


def cases(root, switches):
    """Bound a label group by the next sibling or closing brace.

    Report local textual clues only. Nested statements can be conditional.
    No claim of reaching the code or inferring flow after a goto.
    """
    cases_by_file = defaultdict(list)
    for r in switches:
        cases_by_file[r[0]].append(r)
    result = []
    for name, rows in cases_by_file.items():
        raw = (root/f'analysis/decomp_all/{name.lower()}.c').read_bytes().decode('latin1').replace('\r','')
        text = re.sub(r'/\*.*?\*/|//[^\n]*|"(?:\\.|[^"\\])*"',
                      lambda m:'\n'*m[0].count('\n'),raw,flags=re.S)
        lines = text.split('\n')
        for r in rows:
            labels = []
            start = r[1]-1
            depth, opened = 0, False
            for n in range(start,len(lines)):
                line = lines[n]
                if depth==1:
                    m = re.match(r'\s*(?:case\s+([^:]+)|default):',line)
                    if m:
                        k = m[1] or 'default'
                        if re.fullmatch(r'0x[0-9a-f]+|\d+',k):
                            k = str(int(k,0))
                        labels.append((n,k))
                depth += line.count('{')-line.count('}')
                opened |= depth>0
                if opened and not depth:
                    break
            need(sum(k!='default' for _,k in labels)==r[4], ('case group',name,r[1]))
            group, total = [], 0
            for j,(line,value) in enumerate(labels):
                group.append(value)
                limit = labels[j+1][0] if j+1<len(labels) else n
                body = '\n'.join(lines[line+1:limit]).strip()
                if not body and j+1<len(labels):
                    continue
                calls = list(dict.fromkeys(x.upper() for x in re.findall(
                    r'(?:FUN__text__00|func_0x00|FUN_00)([0-9a-f]{6})\s*\(',body)))
                if '424F80' in calls:
                    effect = '含断言'
                elif calls:
                    effect = '含直接调用'
                elif 'goto ' in body:
                    effect = '转至标签'
                elif 'FID_conflict__store_str(' in body:
                    effect = '字符串写入线索'
                elif re.fullmatch(r'switchD__\w+:',body):
                    effect = '共用出口标签'
                elif not body or body=='break;':
                    effect = '空或跳出'
                elif 'return' in body:
                    effect = '含返回'
                elif re.search(r'(?<![=!<>])=(?!=)',body):
                    effect = '含赋值'
                else:
                    effect = '其他'
                result.append([name,line+1,r[1],' / '.join(group),effect,' '.join(calls)])
                group, total = [], total+1
            r.append(total)
    need(len(result)==3598 and all(r[4]!='其他' for r in result), 'review changed case grouping')
    print('case groups',len(result),Counter(r[4] for r in result))
    return ['分支内容','地址 组末标签行 switch行 取值 结构线索 直接调用',result,[4],
            '合并连续共用代码的 case。列出本组直到下一个同级标签之前的文本特征，包含嵌套分支。调用可能带条件，不追踪跳转后的行为。']



def real_tables(report, image):
    """Decode each REA memory jump. Only emit slots with a bounded input."""
    from capstone import Cs, CS_ARCH_X86, CS_MODE_32
    engine = Cs(CS_ARCH_X86, CS_MODE_32)
    engine.detail = True
    rows, main = [], []
    def hx(a):
        return f'{a:X}' if a else ''

    # Allocation wrapper -> constructor instruction installing the task vtable.
    installs = dict(zip('506150 45E8D0 460040 44D280 4ABA70 4B89A0 4B9120 4BD6F0 4D9F30 451080 '
                        '42FCD0 4FB1E0 4E3890 4439D0 443AC0 4D1820 49F570 4A16C0 4C1D30'.split(),
                        '506268 45EA0F 46017F 44D3C3 4AB619 4B8B71 4B8F48 4BD568 4D9BC9 45121C '
                        '42FE0F 4FB2F8 4E39A8 443D7B 443D7B 4D1938 49F438 4A13F9 4C1974'.split()))
    for name, data in report['entries'].items():
        for site in data[3]:
            pc = int(site,16)
            off = pc-0x400000
            if image[off:off+2] != b'\xff\x24':
                ins = next(engine.disasm(image[off:off+7],pc))
                need(ins.mnemonic=='jmp',site)
                rows.append([name,site,'单指针',ins.op_str.split('ptr ')[-1],'','','','',''])
                continue
            need(image[off+2] in (0x85,0x8d,0x95),site)
            table = u32(image,off+3)
            remap, default, first = 0, 0, 0
            if site in report['bounds']:
                kind = '比较上界'
                start = int(report['bounds'][site],16)
                seq = list(engine.disasm(image[start-0x400000:off],start))
                need(seq[0].mnemonic=='cmp' and seq[-1].address+seq[-1].size==pc,site)
                last = seq[0].operands[-1].imm
                default, = [i.operands[0].imm for i in seq if i.mnemonic=='ja']
                for i in seq:
                    if 'byte ptr' in i.op_str and i.mnemonic in ('movzx','mov'):
                        remap = i.operands[1].mem.disp
                need(0<last<4096, (site,last))
            elif site in ('54B75E','55CC2F','55FAF1'):
                # JBE from 54B955 (EBP = 13), 55D1F3 and 55FF1D.
                kind = '后向条件'
                last = 13 if site=='54B75E' else 9
            else:
                # Repeated copy helpers have shared forward/reverse tails.
                # The unaligned short-copy paths use *negative* residual counts.
                need(name in ('56D4D0','5855A0','848490','8487D0'),site)
                kind = '内存复制'
                first,last = {0x148:(0,3),0x60:(1,3),0x158:(-3,-1),0xdc:(0,7),
                              0x2e0:(0,3),0x290:(-7,0),0x1e8:(1,3)}[table-int(name,16)]
            targets = defaultdict(list)
            for x in range(first,last+1):
                index = image[remap-0x400000+x] if remap else x
                dest = u32(image,table-0x400000+index*4)
                need(0x400000 <= dest < len(image)+0x400000,(site,x,hx(dest)))
                targets[dest].append(x)
                if name=='49E2B0':
                    end = next((z for z in sorted(set(u32(image,0x9e4d3+4*i) for i in range(25)))
                                if z>dest),0x49e4af)
                    calls = ' '.join(t for a,t in data[4] if dest<=int(a,16)<end)
                    links = []
                    for wrapper in calls.split():
                        if wrapper not in installs:
                            continue
                        ctor = report['entries'][wrapper][4][1][1]
                        write = int(installs[wrapper],16)
                        ins = next(engine.disasm(image[write-0x400000:write-0x400000+12],write))
                        need(ins.mnemonic=='mov' and int(ctor,16)<=write<int(ctor,16)+512,wrapper)
                        vt = ins.operands[-1].imm
                        tick = hx(u32(image,vt-0x400000))
                        need(tick in report['entries'],tick)
                        links.append(f'{ctor} → {hx(vt)} → {tick}')
                    note = {0:'开场',1:'标题',2:'试玩标题',3:'选项',6:'运行脚本任务',7:'新周',8:'返校',9:'编班和个人资料各自构造',
                            10:'出击准备',11:'战术结果',12:'总战果与周历',13:'存读进度',14:'网络任务',15:'网络任务',
                            16:'战术',17:'ComingTask',18:'结尾',20:'调用 45A2C0',23:'演示任务',
                            22:'载入 MENU001 并启动脚本任务',24:'动态拼装 ADV 文件路径并载入'}
                    main.append([x,hx(dest),calls,' · '.join(links),note.get(x,'共用清标志出口' if dest==default else '')])
            lookup = ' · '.join(','.join(map(str,values))+'→'+hx(addr)
                                for addr,values in targets.items())
            rows.append([name,site,kind,hx(table),hx(remap),f'{first}…{last}',hx(default),len(targets),lookup])
    # Separately check the original executable sections for the same
    # absolute SIB encoding. A hit is an instruction candidate, not a root.
    known = {r[1] for r in rows}
    extras = []
    for m in re.finditer(re.escape(bytes.fromhex('ff24')),image):
        off = m.start()
        if not (0x1000<=off<0x192000 or 0x40e000<=off<0x46e000):
            continue
        pc = off+0x400000
        if image[off+2] not in (0x85,0x8d,0x95) or hx(pc) in known:
            continue
        table = u32(image,off+3)
        if pc==0x58839d:
            need(image[off-3:off]==bytes.fromhex('83e03f'),pc)
            kind, last, remap, default = '掩码上界',63,0,0
        else:
            kind = '错误码候选' if 0x565000<=pc<0x56c000 else '补回分支'
            at = off-16 if image[off-7:off-4]==bytes.fromhex('0fb680') else off-9
            seq = list(engine.disasm(image[at:off],at+0x400000))
            need(seq[0].mnemonic=='cmp' and seq[1].mnemonic=='ja' and
                 seq[-1].address+seq[-1].size==pc,pc)
            last,default = seq[0].operands[-1].imm,seq[1].operands[0].imm
            remap = seq[2].operands[1].mem.disp if seq[-1].mnemonic=='movzx' else 0
        targets = defaultdict(list)
        for x in range(last+1):
            index = image[remap-0x400000+x] if remap else x
            dest = u32(image,table-0x400000+index*4)
            need(0x401000<=dest<0x592000, (pc,x,dest))
            targets[dest].append(x)
        owner = {0x4d9dfc:'4D9D50',0x53ac05:'537856'}.get(pc,'')
        lookup = ' · '.join(','.join(map(str,values))+'→'+hx(addr)
                            for addr,values in targets.items())
        extras.append([owner,hx(pc),kind,hx(table),hx(remap),f'0…{last}',hx(default),len(targets),lookup])
    need(len(extras)==45 and u32(image,0x35e454)==0x53abc8,'supplemental tables')
    print('jumps', Counter(r[2] for r in rows), 'remap',sum(bool(r[4]) for r in rows))
    need(len(main)==25 and main[22][2]=='4CE210 4D1820' and
         image[0x1a07fc:0x1a0814].lower().endswith(b'menu001.ybc') and
         u32(image,0x9e3fb)==0x5a07fc, 'main menu')
    return [
        ['机器跳表','函数 跳转点 类型 表或指针 字节重排 索引范围 越界出口 目标数 索引到目标',rows,[2],
         '来自 REA 的内存跳转，按原字节解表。范围是进入跳表前的索引，可能已减去基数。单指针不推算槽数，复制例程含负下标。'],
        ['主循环','请求号 落点 该块直接调用 构造函数→虚表→首项 用途线索',main,[],
         '49E304 查 49E4D3。原 C 文件仅留警告。按地址分块，调用可能附带条件。请求 22、24 是否有正常玩家入口另核。'],
        ['补充跳表','关联函数 跳转点 类型 表 字节重排 索引范围 越界出口 目标数 索引到目标',extras,[2],
         '独立扫描可执行节 FF 24 加三种绝对表寻址。排除 REA 已列位置，核比较、掩码和目标范围。未绑定导出函数的指令不据此推定可达。'],
    ]


def rea_tables(root, image, db):
    import gzip
    packed = (root/'analysis/game-mechanisms-rea-v2.json.gz').read_bytes()
    need(sha256(packed).hexdigest() in (root/'docs/game_mechanisms.md').read_text(encoding='utf8'),
         'REA report differs from reviewed digest')
    report = json.loads(gzip.decompress(packed))
    need(report['image']==sha256(image).hexdigest(), 'REA input mismatch')
    exports = {r[0]:r for r in db[8][2]}
    functions = report['entries']
    need(set(exports)==set(functions)|set(report['unavailable']), 'REA coverage')
    need(report['unavailable']==['837D03'] and set(report['overlaps'])=={'415570','837D03'},
         'review changed boundaries')
    incoming, ids, sites = defaultdict(set), defaultdict(set), set()
    for owner, row in functions.items():
        if owner in report['overlaps']:
            continue
        for addr, callee in row[4]:
            pc = int(addr,16)
            off = pc-0x400000
            need(image[off]==0xe8 and pc+5+unpack_from('<i',image,off+1)[0]==int(callee,16),
                 ('REA call changed',owner,addr))
            sites.add(addr)
            incoming[callee].add(owner)
    need(len(sites)==22209 and incoming['496390']=={'451670','4653D0'}, 'REA calls')
    for r in db[0][2]:
        refs = r[5]+' '+r[6]+' '+' '.join(path for _,path in r[7] if 'decomp_all/' in path)
        for addr in re.findall(r'(?<![A-Za-z0-9])[4-8][a-fA-F0-9]{5}(?![A-Za-z0-9])',refs):
            if addr.upper() in exports:
                ids[addr.upper()].add(r[0])
    # Test aligned words in .rdata and .data as reference candidates.
    # A matching constant need not be a pointer or an installed callback.
    pointers = defaultdict(list)
    for offset in range(0x192000,0x40c000,4):
        value = u32(image,offset)
        if 0x401000 <= value < 0x85e000 and f'{value:X}' in exports:
            pointers[f'{value:X}'].append(f'{offset+0x400000:X}')
    from capstone import Cs, CS_ARCH_X86, CS_MODE_32
    engine = Cs(CS_ARCH_X86,CS_MODE_32)
    engine.detail = True
    literals = defaultdict(list)
    def decode(site):
        va = int(site,16)
        return next(engine.disasm(image[va-0x400000:va-0x400000+15],va))
    for source, site, op, name in report['refs']:
        ins = decode(site)
        need(ins.mnemonic.upper()==op and ins.operands[-1].imm==int(name,16),site)
        literals[name].append(f'{source}@{site} {op}')
    stores = report['stores']
    for source, site, field, value in stores:
        ins = decode(site)
        need(ins.mnemonic=='mov' and ins.operands[0].mem.disp==int(field,16) and
             ins.op_str.split(', ')[-1].upper().removeprefix('0X')==value.upper().removeprefix('0X'),site)
    need(len(stores)==21 and not literals['496390'], 'field writes')
    kinds, graph = {}, []
    for key,row in exports.items():
        category = ('入口冲突' if key in report['overlaps'] else '正文引用' if ids[key] else
                    '模块归档' if row[1] else '文件名线索' if row[5] else
                    '有直接来调' if incoming[key] else
                    '指令引用' if literals[key] else '数据同值' if pointers[key] else '待找上游')
        kinds[key] = category
    for key,row in exports.items():
        source = functions.get(key)
        if key in report['overlaps']:
            source = None
        length, cond, ind, jumps, direct = source or ('','','',[],[])
        to = sorted({fn for pc,fn in direct})
        # Compact long fan-in lists. Every site is kept in the gzipped report.
        callers = sorted(incoming[key])
        note = {'415570':'415530 中 41556F 指令内部','837D03':'首次落在 837CB6，重查仍重叠',
                '576B40':'与 576B57 共用 576B60 后的浮点参数处理',
                '576B57':'与 576B40 共用 576B60 后的浮点参数处理',
                '572560':'浮点分类','57DE80':'浮点边界判断','57E0F0':'浮点整数性判断',
                '408130':'408153 常真回跳，后方表不计为可达入口'}.get(key,'')
        graph.append([key,kinds[key],' '.join(sorted(ids[key])),row[1] or row[5],len(callers),
                      ' '.join(callers[:12])+(' …' if len(callers)>12 else ''),
                      ' '.join(to),cond,ind,' '.join(jumps),note,' '.join(pointers[key]),' · '.join(literals[key])])
    need(Counter(kinds.values())=={'正文引用':156,'入口冲突':2,'模块归档':1088,'文件名线索':192,
                                  '指令引用':447,'数据同值':722,'有直接来调':2480,'待找上游':840},
         'reconcile function evidence summary')
    print('linkage', Counter(kinds.values()), 'calls',len(sites),
          'conditional',sum(r[7] or 0 for r in graph),'indirect',sum(r[8] or 0 for r in graph))
    additional = real_tables(report,image)
    indexed = Counter(r[0] for r in additional[0][2] if r[2]!='单指针')
    need({k for k,v in exports.items() if indexed[k]!=v[2]}==
         {'49E2B0','408130','4D9D50','53780B','537856'}, 'dispatch exceptions')
    queries = [[name,'函数' if 'procedure_callers' in q else '数据',
                ' '.join(q.get('procedure_callers',[])), ' '.join(q['xrefs'])]
               for name,q in report['queries'].items()]
    return [
        ['REA调用','函数 归类 机制编号 模块或文件 来调数 来调示例 直接调用 条件跳转 间接调用 内存跳转点 备注 数据同值地址 其他指令引用',graph,[1],
         '按入口冲突、正文提及、模块、文件名、直接来调依次归类。来调按函数去重至多显示前12个，直接调用为E8目标。数据同值只查 .rdata 和 .data 对齐字，未证实是指针。指令引用列为来源函数@指令地址，含直接跳转与立即数同值。正文引用不等于掌握整个函数。'],
        *additional[:2],
        ['交叉引用','地址 类型 REA调用方 REA引用点',queries,[1],
         '对重点函数和数据的定向请求，保留提供方实际结果。空结果不能排除表内引用或计算地址。'],
        ['字段写入','函数 指令 字段偏移 来源值',stores,[2],
         '本轮汇编中按固定偏移写 +117C3C 字节、+76C6 字的 MOV。前者参数见 496390，后者 CX 在 4A6460 中保留原值或取 6。不能排除别名或整体复制。'],
        additional[2],
    ]


def extend(root, data_dir, image, commands, segments, db):
    ids = 'A04 A15 B08 B18 C07 C08 D08 D09 D13 E10 E11 E12 E13 E16 F03 F04 F09 G04 G05 G07 H06 H13 I09'.split()
    rows = {r[0]:r for r in db[0][2]}
    db.append(['二次复核',db[0][1],[rows[k] for k in ids],[4,1,3],
               '上一版待核的 23 项。上方数字按全部 130 项统计。常规未开指所查原版路径不能进入，不推断资源无用。'])
    db.extend(scripts(data_dir,commands,segments,image,db))
    db.extend(domains(image))
    db[9][1] += ' 分组数'
    db.append(cases(root,db[9][2]))
    db.extend(rea_tables(root,image,db))
    return db
