"""Fifth mechanism inventory. Keep the v4 cohorts frozen, including decoder gaps."""
from bisect import bisect_right
from collections import Counter, defaultdict
from itertools import accumulate
import gzip
import json
import re
import subprocess

from capstone import Cs, CS_ARCH_X86, CS_MODE_32
if __package__:
    from .mechanism_activation import cfg, need, packed, digest
    from .mechanism_history import history
    from .mechanism_callbacks import callbacks, callback_tables
else:
    from mechanism_activation import cfg, need, packed, digest
    from mechanism_history import history
    from mechanism_callbacks import callbacks, callback_tables


def hx(n):
    return f'{n:06X}'


def cohorts(db,sites):
    functions = {int(r[0],16) for r in db[35][2] if r[1] not in ('实机入口','冷启动表槽')}
    for group,fingerprint in [(functions,'20dfc3c02b25b94e5c360c28e212ff43c09afbda2d7e6aa6be0b99eef1e12b35'),
                              (sites,'b0fbf8a7b5b46d967f03053270f70e9365ccac742cbc8efb41053f1b795c407e')]:
        need(digest(''.join(hx(n)+'\n' for n in sorted(group)).encode())==fingerprint,'fourth inventory changed')
    return functions


def baseline(root,image):
    source = subprocess.check_output(['git','show','4ea2595e:docs/game_mechanisms.html'],cwd=root).decode()
    db = json.JSONDecoder().raw_decode(source.split('const db=',1)[1])[0]
    names = {r[0] for r in db[35][2]}
    exports = {r[0] for r in db[8][2]}
    _,_,sites,_ = cfg(image,exports,names,db[21][2]+db[25][2])
    return cohorts(db,sites),sites,sorted(int(n,16) for n in exports)


def manifest(root,image):
    functions,sites,exports = baseline(root,image)
    # A lower neighbor is a search hint, never proof of function membership.
    roots = {exports[bisect_right(exports,site)-1] for site in sites}
    roots.update(exports[exports.index(n)-1] for n in (0x415570,0x837d03))
    entries = packed(root/'analysis/game-mechanisms-rea-v2.json.gz')['entries']
    keys = set(map(hx,sites))
    roots.update(int(n,16) for n,r in entries.items() if r[2] or keys.intersection(r[3]))
    fields = {0x618fb8,0x6190d0,0x738998,0x738af8,0x872c00,0x872c50,0x872db0,0x86e81c}
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    for a in sites:
        ins = next(md.disasm(image[a-0x400000:a-0x400000+15],a))
        if re.fullmatch(r'dword ptr \[0x[0-9a-f]+\]',ins.op_str):
            slot = int(ins.op_str[11:-1],16)
            if 0x400000<=slot<0x400000+len(image)-3:
                fields.add(slot)
    def names(values):
        return sorted(f'{a:x}' for a in values)
    return names(exports),names(functions|roots),names(fields),names(functions)


def summarize_runtime(root,image,sources,target):
    """Store REA ownership and slot evidence, without embedding original assembly."""
    source, = sources
    functions,sites,exports = baseline(root,image)
    manifest_bytes = (source/'roots.tsv').read_bytes()
    need(manifest_bytes==''.join(f'0x{a:x}\tfunction\tcheck_{a:x}\n' for a in exports).encode(),'REA seeds')
    v3 = packed(root/'analysis/game-mechanisms-rea-v3.json.gz')
    need(digest(image)==v3['image'],'original')
    raw = gzip.decompress((source/'responses.gz').read_bytes())
    bodies,owners,slots,callers = {},defaultdict(set),{},{}
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    for line in raw.splitlines():
        kind,address,result = json.loads(line)
        n = int(address,16)
        if kind=='procedure_assembly':
            start = int(result.split(':',1)[0],16)
            body = result.splitlines()
            bodies[hx(n)] = [hx(start),len(body),digest(result.encode())]
            if n in functions:
                need(start==n and bodies[hx(n)][1:]==v3['entries'][hx(n)][:2],hx(n))
            for row in body:
                pc,instr = row.split(': ',1)
                a = int(pc,16)
                if a in sites:
                    decoded = next(md.disasm(image[a-0x400000:a-0x400000+15],a))
                    need(decoded.mnemonic.upper()==instr.split()[0],row)
                    owners[hx(a)].add(hx(start))
        else:
            need(kind in ('xrefs','procedure_callers') and isinstance(result,list),'REA response')
            tab = slots if kind=='xrefs' else callers
            tab[hx(n)] = sorted({hx(int(k.split(':')[-1],16)) for k in result})
    need(len(bodies)==1688 and len(slots)==862 and len(callers)==451,'query coverage')
    need(all(hx(f) in bodies and not slots[hx(f)] and not callers[hx(f)] for f in functions),'new upstream')
    result = dict(image=digest(image),engine=v3['engine'],roots=digest(manifest_bytes),
                  results=digest(raw),bodies=bodies,slots=slots,callers=callers,
                  sites={hx(a):sorted(owners[hx(a)]) for a in sorted(sites)},
                  functions=sorted(map(hx,functions)))
    print('confirmed',sum(map(bool,result['sites'].values())),len(bodies),len(slots),len(functions))
    write_summary(target,result)


def write_summary(target,result):
    with target.open('xb') as f:
        f.write(gzip.compress(json.dumps(result,sort_keys=True,separators=(',',':')).encode(),mtime=0))



def imported_slots(root):
    names = {}
    for stem,base in [('hermit_real_iat',0),('hermit_game_iat',0x400000)]:
        table = json.loads((root/'analysis'/f'{stem}.json').read_text())
        names.update({base+int(k):v for k,v in table.items()})
    aliases = {}
    for file in ('school_retained_crt_fixture','school_retained_scheduler'):
        txt = (root/'tools'/f'{file}.py').read_text(encoding='utf8')
        for addr,api in re.findall(r"0x(592[0-9a-f]{3}):\('(\w+)'",txt):
            if int(addr,16) not in names:
                aliases[int(addr,16)] = api
    return names,aliases


def decode(md,image,pc):
    off = pc-0x400000
    a,_,op,arg = next(md.disasm_lite(image[off:off+15],pc))
    need(a==pc,hx(pc))
    fixed = int(arg[11:-1],16) if re.fullmatch(r'dword ptr \[0x[0-9a-f]+\]',arg) else None
    return op,arg,fixed


def vector_callbacks(root,image):
    """Check literal fourth arguments at REA direct calls, including paired unwind paths."""
    entries = packed(root/'analysis/game-mechanisms-rea-v2.json.gz')['entries']
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    targets,rows = defaultdict(set),[]
    for n,e in entries.items():
        for address,callee in e[4]:
            if callee not in ('56DDA0','56DE40'):
                continue
            ctor = callee=='56DDA0'
            site = 0x56ddee if ctor else 0x56de9b
            a,b = int(n,16),int(address,16)
            ops = list(md.disasm_lite(image[a-0x400000:b-0x400000+5],a))
            need(ops[-1][0]==b and ops[-1][2:]==('call','0x'+callee.lower()),address)
            pushes = [i for i,(_,_,op,_) in enumerate(ops) if op=='push']
            start = pushes[-5 if ctor else -4]
            need(not any(ins[2] in ('call','pop','jmp') for ins in ops[start:-1]),address)
            target = int(ops[pushes[-4]][3],16)
            cleanup = int(ops[start][3],16)
            need(all(0x401000<=p<0x592000 for p in [target,cleanup]),address)
            targets[site].add(target)
            targets[0x56df38].add(cleanup)
            rows.append([hx(site),n,address,callee,hx(target),hx(cleanup)])
    need(Counter(r[0] for r in rows)=={'56DDEE':43,'56DE9B':96},'vector parents')
    need(image[0x16de17:0x16de1b]==b'\x8b\x45\x18\x50' and
         image[0x16debb:0x16debf]==b'\x8b\x4d\x14\x51','cleanup transfers')
    return targets,sorted(rows)


def residual_rows(root,image,db,functions,sites,rt,imports):
    deltas = packed(root/'analysis/game-mechanisms-rea-v4.json.gz')['runs'][0]['pc_deltas']
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    inner,calls,out,edges = set(),set(),[],Counter()
    for a in sorted(functions):
        for pc in accumulate(deltas[hx(a)],initial=a):
            inner.add(pc)
            op,arg,slot = decode(md,image,pc)
            if op=='call':
                calls.add(pc)
            if op in ('call','jmp') and not arg.startswith('0x'):
                edges[a] += 1
                out.append([hx(a),hx(pc),op,arg,imports.get(slot,'')])
    need(not inner&sites and (len(edges),len(out))==(83,264),'inside cohort')
    frames = {}
    need((len(inner),len(calls))==(23381,1605),'body extent')
    need(decode(md,image,0x8496ac)[:2]==('call','0x835d60'),'startup transfer')
    records = history(root,image,functions,sites,inner=inner,inner_calls=calls,frames=frames)
    need(digest(json.dumps(records,ensure_ascii=False,separators=(',',':')).encode())==
         'bbd7610dca0c4d98b35d79c0772e280ca7d83566ef172dc479f134039fba43d2','history')
    prior = defaultdict(list)
    for v,n,starts,visits in rt['replay']:
        need(starts==visits>0 and int(n,16) in functions,'new incoming call')
        prior[n].append(f'第{v}版 ×{starts}')
    forced = Counter(r[0] for r in records if r[1]=='入口')
    rows = []
    for n,reason,cat,role,note,_,count,_,_,direct,*_ in db[35][2]:
        a = int(n,16)
        if a not in functions:
            continue
        grade = '旧记录强制' if n in forced else '复跑强制' if n in prior else '未见执行'
        if n=='8495E3':
            grade = '原生函数体'
            role = '启动参数与启动转交'
            note = '8496AC 直接调用 835D60。原生链中保存返回值 8496B1。未据此推断首地址入口。'
        rows.append([n,grade,cat,role,reason,note,count,direct,edges[a],sum(r[0]==n for r in records),'、'.join(prior.get(n,[]))])
        if cat in ('规则候选','游戏辅助','游戏诊断'):
            need(not edges[a],n)
    need(len(rows)==445 and len(forced)==4 and len(prior)==9 and not forced.keys()&prior.keys(),'residuals')
    print('body PCs',len(inner),'call PCs',len(calls),'inside',len(out),'historical rows',len(records))
    return records,rows,out,frames


def provisional(pc,owner,tag,source):
    if tag=='mapctrl':
        if owner=='43FD80':
            return '地图·接口参数','第三参数传入接口，虚表具体目标未见。'
        need(owner in ('43E010','43E540','43EBA0','43F480'),owner)
        return '地图·绘制接口','所在函数经 4142B0 取 +B210 的设备对象。目标依实例而定。'
    if pc in (0x42a45a,0x42a475):
        return '目录选择','42A370 调用系统目录选择，之后经接口清理。'
    if pc<0x420000:
        return '前段·引擎候选',source or '按地址段暂归，未确认接口对象。'
    if pc>=0x800000:
        return '附加段·动态','缺少调用时的对象或寄存器。'
    if 0x56d000<=pc<=0x56d065:
        return '异常与成员转调','跳转经寄存器，需追调用者传参。'
    if pc>=0x56cbca:
        return '运行库附近',source or '按代码位置暂归，可能转入应用层。'
    need(pc>=0x520000,hx(pc))
    return '图形与通用库附近',source or '按代码位置暂归，接口目标未知。'


def probe_tables(rt):
    stages = ['首表','中间','末表']
    extra = defaultdict(list)
    for index,selector,*edges in rt['additional']:
        for stage,(n,dst) in zip(stages,edges):
            extra[n].append((index,stage,selector,dst))
    appendix = []
    for n,values in sorted(extra.items()):
        index,stage = values[0][:2]
        need([x[:3] for x in values]==[(index,stage,i) for i in range(8)],n)
        dest = [x[-1] for x in values]
        appendix.append([n,index,stage,len(set(dest)),' '.join(dest)])
    probes = []
    for n,i,case,dst,obs in rt['probes']:
        fmt = {'421F88':'工作体入口即停','4828A0':'新时长、数值、取数次数','4B93C0':'战斗记录 +45',
               '49027B':'状态、时长、停止地址' if case=='空状态槽' else
                         '状态、时长、辅助值、取数次数' if len(obs)==4 else '状态、时长',
               '490AFB':'计数、停止地址' if case.startswith('计数') else '状态、时长、计数',
               '4DCF56':'HP、MP回复间隔、ENGAGE' if len(obs)==3 else '修正区 16 个有符号短值和 1 个双字',
               '4DFAF8':'前三短值' if len(obs)==3 else '快照字节 +00…+0C'}[n]
        result = '直接测值' if n in ('4B93C0','4828A0') else '进入' if dst else '未分派'
        probes.append([n,i,case,result,dst,fmt,' '.join(map(str,obs))])
    equip = {tuple(map(int,case.split())):values[0] for pc,_,case,_,values in rt['probes']
             if pc=='4B93C0' and len(case.split())==2}
    need(len(equip)==400 and sum(equip[a,b]!=equip[b,a] for a,b in equip if a<b)==66,'gear order')
    need(len(appendix)==768 and len(probes)==1197,'runtime probes')
    return appendix,probes


def site_rows(root,image,db,rea,sites,functions,records,appendix,probes,frames):
    names,aliases = imported_slots(root)
    source = {r[0]:(r[1],r[5]) for r in db[8][2]}
    tasks = callbacks(root,image,sites)
    vector,vrows = vector_callbacks(root,image)
    wrapped = {r[0]:r[2] for r in appendix}
    links,prior,observed,sim = (defaultdict(set) for _ in range(4))
    samples = Counter()
    for n,kind,grade,_,_,_,target in records:
        if kind!='调用点':
            continue
        samples[n] += 1
        level = '原生' if grade.startswith('原生截面') else '隔离'
        prior[n].add(('强制组' if '强制组' in grade else level)+('EIP' if 'EIP' in grade else '栈' if '返回链' in grade else ''))
        if target:
            observed[n].add(target)
    for n,_,_,_,target,_,_ in probes:
        if target:
            sim[n].add(target)
    for n,_,_,_,targets in appendix:
        sim[n].update(targets.split())
    for a,(_,values,_) in tasks.items():
        links[hx(a)].update(map(hx,values))
    for a,values in vector.items():
        links[hx(a)].update(map(hx,values))
    need(all(not (observed[n]|sim[n])-links[n] for n in set(observed)|set(sim) if n not in wrapped),
         'unexpected targets')
    need(not functions.intersection(int(t,16) for tab in (links,sim,observed) for row in tab.values() for t in row),
         'new residual target')
    need(set(links)|set(sim)|set(observed)<=set(rea['sites']),'new PC')
    def joined(vals):
        return ' '.join(sorted(vals))

    md = Cs(CS_ARCH_X86,CS_MODE_32)
    rows = []
    for pc in sorted(sites):
        n = hx(pc)
        op,arg,slot = decode(md,image,pc)
        groups = rea['sites'][n]
        need(len(groups)<=1 and op in ('call','jmp'),n)
        owner = joined(groups)
        symbol = names.get(slot,'')
        if not owner:
            need(n.startswith('83') and not samples[n] and not sim[n],n)
            kind = '边界待核'
            desc = '仅顺序解码。'+('槽同名 '+symbol if symbol else '未认定为真实指令。')
        elif slot is not None:
            need(n in rea['slots'][hx(slot)],n)
            if symbol:
                kind,desc = '导入表具名',symbol
            elif slot in aliases:
                kind,desc = '适配器标注',aliases[slot]+' · 仅有平台适配表命名'
            else:
                kind = '固定槽未定'
                desc = '与导入槽相邻，名称未知。' if slot>>12==0x592 else '未取得该次调用前的槽值。'
        elif n in wrapped:
            kind,desc = '附加段·受控',wrapped[n]+' · 直接启动包装函数，未证实上游。'
        elif pc in tasks:
            kind,_,desc = tasks[pc]
        elif pc in vector:
            kind,desc = '数组生命期',{0x56ddee:'逐元素构造',0x56de9b:'逐元素析构',
                                    0x56df38:'异常路径清理，沿上两处传入的析构指针'}[pc]
        else:
            kind,desc = provisional(pc,owner,*source.get(owner,('','')))
        shape = ('固定槽' if slot else '寄存器' if '[' not in arg else '栈或帧' if '[ebp ' in arg or '[esp ' in arg
                 else '索引' if '*' in arg else '基址寻址')
        detail = '附加段' if n in wrapped else '探针' if sim.get(n) else '数组实参' if pc in vector else ''
        grade = ('实到目标' if observed[n] or sim[n] else '未取连续目标' if samples[n] else '无执行记录')
        rows.append([n,kind,grade,joined(prior[n]),samples[n],detail,owner,op,shape,arg,desc,
                     joined(links[n]),joined(observed[n]|sim[n])])
    need(Counter(r[7] for r in rows)=={'call':3435,'jmp':40} and sum(not r[6] for r in rows)==123,'sites')
    print('categories',Counter(r[1] for r in rows),'observations',Counter(r[2] for r in rows))
    stacks = pair_frames(root,image,frames,links,rea)
    inferred = defaultdict(set)
    for r in stacks:
        inferred[r[0]].add(r[2])
    for r in rows:
        r.append(joined(inferred[r[0]]))
    return rows,vrows,stacks


def pair_frames(root,image,frames,links,rea):
    """A nested saved return is evidence for a candidate body, never a stepped edge."""
    entries = packed(root/'analysis/game-mechanisms-rea-v2.json.gz')['entries']
    bodies = defaultdict(set)
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    for n,entry in entries.items():
        for pc,_ in entry[4]:
            a = int(pc,16)
            if image[a-0x400000]==0xe8:
                bodies[a+5].add(n)
    for pc,owners in rea['sites'].items():
        a = int(pc,16)
        _,sz,op,_ = next(md.disasm_lite(image[a-0x400000:a-0x400000+15],a))
        if op=='call':
            bodies[a+sz].update(owners)
    rows = []
    for (pc,label,ret,file),(field,count) in sorted(frames.items()):
        if len(bodies[ret])!=1:
            continue
        n, = bodies[ret]
        if n not in links[hx(pc)]:
            continue
        rows.append([hx(pc),label.strip('·'),n,hx(ret),'analysis/'+file,field,count])
    return rows


def fifth_review(root,image,db):
    docs = (root/'docs/game_mechanisms.md').read_text(encoding='utf8')
    def verified(stem):
        path = root/'analysis'/f'game-mechanisms-{stem}-v5.json.gz'
        need(digest(path.read_bytes()) in docs,stem+' digest')
        report = packed(path)
        need(report['image']==digest(image),'source image')
        return report

    rea,rt = verified('rea'),verified('runtime')
    sites = {int(k,16) for k in rea['sites']}
    functions = cohorts(db,sites)
    need(rea['functions']==sorted(map(hx,functions)) and len(db)==41,'inventory')
    records,residual,out,frames = residual_rows(root,image,db,functions,sites,rt,imported_slots(root)[0])
    appendix,probes = probe_tables(rt)
    rows,vectors,stacks = site_rows(root,image,db,rea,sites,functions,records,appendix,probes,frames)
    tabs = callback_tables(root,image)
    gear = defaultdict(list)
    for i in range(1,360):
        off = 0x2d514d+56*i
        if 0x19 in image[off:off+3]:
            gear[image[off-13]].append(str(i))
    need(sum(map(len,gear.values()))==20 and len(gear)==11,'equipment sources')
    tabs[2][1] += ' 物品号 优先级'
    for row in tabs[2][2]:
        if row[0] in (11,12):
            row[2] += '，目标基础攻击类型'+('1 或 4' if row[0]==11 else '2')
        row.extend(['、'.join(gear.get(row[0],[])) or '未见',image[0x2f408b+16*row[0]]])
    hits = defaultdict(set)
    for n,grade,target,*_ in stacks:
        if n=='421F88':
            hits[target].add(grade)
    tabs[0][1] += ' 相邻栈帧'
    tabs[0][3].append(10)
    for task in tabs[0][2]:
        task.append('、'.join(sorted(hits.get(task[3],()))) or '未见')
    revisions = [r for r in db[0][2] if r[0] in ('C06','C07','E15','F10','G01','G05','G07')]
    stat = []
    for kind,num in Counter(r[1] for r in rows).most_common():
        group = [r for r in rows if r[1]==kind]
        stat.append([kind,num,sum('原生' in r[3] or '强制组' in r[3] for r in group),
                     sum('隔离' in r[3] for r in group),sum(bool(r[13]) for r in group),
                     sum(bool(r[12]) for r in group),sum(r[2]=='无执行记录' for r in group)])
    need(len(hits)==8 and len(stacks)==139 and len({(r[0],r[2]) for r in stacks})==16,'paired frames')
    need([sum(r[k] for r in stat) for k in (1,2,3,4,5,6)]==[3475,133,290,5,775,2338],'coverage')
    need(sum(len(r[12].split()) for r in rows)==5555,'transfers')
    db.extend([
        ['运行复核',db[0][1],revisions,[4,1,3],
         '第五版补充七项。原指令受控执行可检验局部规则。原生栈、隔离执行、静态表分开查，重制判定保留原基线。'],
        ['445 个函数','函数 运行证据 三版分类 用途 四版结论 核对说明 指令数 直接下游 内部间接点 历史行 受控启动',residual,[1,2,4],
         '新查 23,381 个指令位置及 1,605 个调用返回点。8495E3 有原生函数体证据。另 13 个只见强制启动。点击内部点数、历史行数查看出处。'],
        ['3475 处间接点','指令地址 归类 连续目标 旧记录 历史行 复核表 REA所属 指令 寻址 操作数 说明或槽名 静态候选 隔离实到 原生栈支持',rows,[1,2,7,8],
         '3,352 个指令地址获 REA 确认。123 处仅解码。实到目标来自隔离连续指令，无法据此判断自然触发。点击历史行、复核表或末列查细节。搜索 =地址 可精准定位。'],
        ['历史覆盖','地址 对象 证据 文件 首个位置 记录量 连续目标',records,[1,2],
         '33 份历史记录。EIP 为停留位置，返回链由保存的返回地址回推。强制组含预置或驱动，隔离含平台适配。截面会重复，visited 按阶段去重，记录量不等于调用次数。'],
        ['受控探针','位置 编号或虚表 条件 结果 实到目标 观测字段 观测值',probes,[0,3],
         '原指令与构造输入。空指针或不满足前置条件时无目标。421F88 停在工作体入口，施加和周期样本可停在下一级。4B93C0、4828A0 是直接测值。偏移为十六进制。'],
        ['附加段','指令地址 包装序号 次序 不同目标 选择值0至7的实到地址',appendix,[2,3],
         '直接从 256 个包装函数启动。每个选择值只测一组输入。未从原生上游触发，目标集仍可能扩大。'],
        *tabs,
        ['数组实参','间接点 外层函数 直接调用 迭代器 回调 清理参数',vectors,[0],
         '由 43 处构造和 96 处析构的压栈实参取得。异常清理 56DF38 经 56DE11、56DEB5 转发。保留未单独导出的地址。'],
        ['函数体内','所属函数 地址 指令 操作数 导入名',out,[2],
         '445 个函数中 83 个另含 264 个间接点，独立于 3,475 处。静态指令不能证明执行。'],
        ['相邻栈帧','间接点 组别 支持目标 内层返回地址 文件 外层首个样本 记录量',stacks,[0,1,2],
         '外层返回地址吻合间接指令末尾，紧邻内层返回地址匹配所查 REA 调用中唯一的候选函数。无帧调用可能被跳过，栈支持弱于连续执行。每行按地址对、分组及文件汇总。'],
        ['覆盖统计','归类 点数 原生含强制 旧隔离 相邻栈帧 连续目标 无执行记录',stat,[],
         '按间接点去重，列间可重叠。原生为 EIP 或可信返回链，连续目标来自隔离测试。点击分类查看对应全部地址。'],
    ])
    return db
