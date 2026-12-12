"""Audit the original instruction coverage across the entire export list."""
import json
import gzip
import struct
from collections import Counter, defaultdict
from itertools import accumulate
import subprocess
from capstone import Cs, CS_ARCH_X86, CS_MODE_32

if __package__:
    from .mechanism_runtime import hx, need, digest, packed, write_summary
else:
    from mechanism_runtime import hx, need, digest, packed, write_summary


def baseline(root):
    text = subprocess.check_output(['git','show','8bd49cd0:docs/game_mechanisms.html'],cwd=root).decode()
    return json.JSONDecoder().raw_decode(text.split('const db=',1)[1])[0]


def manifest(root,image):
    db = baseline(root)
    exports = {r[0].lower() for r in db[8][2]}
    core = set('49e2b0 439e30 4ce210 4d1a80 451670 4536c0 453890 456b20 4daae0 444330 4478e0 447d00 44d730 45eb90 460410 461a70 463250 4fb430 4e3ae0 45a5e0 4598c0 5060b0 42ff40 459650 461690 462e70 4d1640 4d1730 505e80 476dd0 4776a0 47f1d0 480040 480480 480540 480640 480740 4807e0 480a60 480d00 43c1d0 47a590 48e790 48ef60 479f40 46a120'.split())
    core.update(r[idx].lower() for r in db[47][2] for idx in (0,1,3,4))
    fields = set('7e0f04 7f4488 7f448a 5ff720 7a49f4 7a4a00 7a528e 7a5290 7a5296 7a5298 7f4491 7f4505 7e11a8 7f4518 7a50e8 7a52f8 7e17e8 618fb8 7cf46c 6f4088 6190d0 738af8'.split())
    fields.update(r[2].lower() for r in db[47][2])
    need(len(exports)==5927 and core<=exports,'manifest')
    return sorted(exports),sorted(core)+sorted(exports-core),sorted(fields),sorted(core)


def summarize(root,image,sources,output):
    # Shared-tail exports need a second analysis with a smaller set of roots.
    base,subset = sources
    exports,_,_,_ = manifest(root,image)
    frozen = ['415570','837d03','572560','576b40','57de80','57e0f0']
    result = {'image':digest(image),'runs':[]}
    for folder,names in [(base,exports),(subset,frozen)]:
        seeds = (folder/'roots.tsv').read_bytes()
        need(seeds==''.join(f'0x{a}\tfunction\tcheck_{a}\n' for a in names).encode(),'seeds')
        raw = gzip.decompress((folder/'responses.gz').read_bytes())
        body,refs,parents = {},{},{}
        for line in raw.splitlines():
            kind,key,rows = json.loads(line)
            n = hx(int(key,16))
            if kind=='procedure_assembly':
                positions = [int(s.split(':')[0],16) for s in rows.splitlines()]
                body[n] = [hx(positions[0]),digest(rows.encode()),
                           [b-a for a,b in zip(positions,positions[1:])]]
            else:
                need(kind in ('xrefs','procedure_callers'),kind)
                values = refs if kind=='xrefs' else parents
                values[n] = sorted({hx(int(v.split(':')[-1],16)) for v in rows})
        print('REA',len(body),len(refs),len(parents),'absent',
              sorted(set(s.upper() for s in names)-body.keys()),'aliases',
              [(k,v[0]) for k,v in body.items() if v[0]!=k])
        result['runs'].append(dict(seeds=digest(seeds),raw=digest(raw),body=body,refs=refs,parents=parents))
    need(len(result['runs'][0]['body'])==5923,'primary')
    write_summary(output,result)


def decode_report(root,image,db,report):
    full,retry = report['runs']
    exports = {r[0] for r in db[8][2]}
    need(len(exports)==5927 and report['image']==digest(image),'source')
    owners = defaultdict(list)
    stats = {}
    for n in sorted(exports):
        choice = full['body'].get(n)
        kind = '全表'
        if not choice or choice[0]!=n:
            choice = retry['body'].get(n)
            kind = '缩小入口集'
        if not choice or choice[0]!=n:
            stats[n] = ['首址冲突',0]
            continue
        pcs = list(accumulate(choice[2],initial=int(n,16)))
        stats[n] = [kind,len(pcs)]
        for addr in pcs:
            owners[addr].append(n)
    alias = full['body']['837D03']
    need(alias==retry['body']['837D03'] and alias[0]=='837CB6' and len(alias[2])==27 and
         0x837d03 in accumulate(alias[2],initial=0x837cb6),'overlapping instruction set')
    return owners,stats


def walk(image,db,owners):
    """Recover calls lost at indirect switches without bridging the next unrelated export."""
    import re
    switches = {}
    for row in db[21][2]+db[25][2]:
        addresses = [int(x,16) for x in re.findall('→([0-9A-F]{6})',row[-1])]
        if addresses:
            switches[int(row[1],16)] = set(addresses)
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    seeds = {int(r[0],16) for r in db[8][2] if int(r[0],16)<=0x5063a0}
    edges,missed,seen_indirect = [],[],defaultdict(set)
    used = set()
    for start in sorted(seeds):
        queue,visited = [start],set()
        while queue:
            pc = queue.pop()
            while pc not in visited and 0x401000<=pc<0x50af40:
                base = pc
                buf = image[base-0x400000:base-0x400000+2048]
                for here,size,op,arg in md.disasm_lite(buf,base):
                    if here in visited or (here!=start and here in seeds):
                        break
                    visited.add(here)
                    pc = here+size
                    if op.startswith(('ret','iret')) or op in ('int3','ud2','hlt','int'):
                        break
                    if op.startswith(('j','loop')) or op=='call':
                        if arg.startswith('0x'):
                            to = int(arg,16)
                            if op=='call' or (to in seeds and to!=start):
                                edge = [hx(start),hx(here),op,hx(to)]
                                edges.append(edge)
                                if not owners.get(here):
                                    missed.append(edge)
                            else:
                                queue.append(to)
                        elif here in switches:
                            used.add(here)
                            queue.extend(switches[here])
                        else:
                            seen_indirect[here].add(start)
                        if op=='jmp':
                            break
                else:
                    if pc>base:
                        continue
                break
    print('decoded',len(seeds),'switches',len(used),'edges',len(edges),'extra',len(missed),
          'indirect',len(seen_indirect))
    return edges,missed,seen_indirect


def perimeter(db,stats,edges):
    # Declared review interval only. Do not infer game relevance from the interval.
    nodes = {n for n in stats if '42D000'<=n<='5063A0'}
    out = defaultdict(set)
    for f,p,op,t in edges:
        if f in nodes and t in nodes:
            out[f].add(t)
    def reach(roots):
        seen = set()
        work = list(roots)
        while work:
            item = work.pop()
            if item not in seen:
                seen.add(item)
                work.extend(out[item]-seen)
        return nodes&seen
    tasks = {r[3] for r in db[47][2]}
    registry = {r[k] for r in db[47][2] for k in (0,1,4)} | {'49E2B0','49DD70'}
    extra = {x for r in db[43][2] if r[1] in ('状态施加','状态周期','状态数值','技能修正')
             for x in r[12].split()} | {r[k] for r in db[50][2] for k in (4,5)}
    main = reach(tasks)
    support = reach(registry)-main
    indirect = reach(extra)-main-support
    cold = {r[0] for r in db[42][2]} & nodes
    rest = nodes-main-support-indirect-cold
    need(len(rest)==180 and len(nodes)==2249,'secondary group')
    return main,support,indirect,cold,rest


def secondary(root,image):
    db = baseline(root)
    rec = packed(root/'analysis/game-mechanisms-rea-v7.json.gz')
    owners,stats = decode_report(root,image,db,rec)
    edges,_,_ = walk(image,db,owners)
    rest = perimeter(db,stats,edges)[-1]
    # Include all candidates plus additional branch handlers.
    names = sorted((rest | set('45ECC0 45EDF0 45EFB0 45F810 44DAD0 44D5B0 4E3070 49E1B0 49DD70 450290 4296B0 4CE560 453F10 4DAB50 4DAE70 4DDBB0 4750B0 4DA710'.split())) & stats.keys())
    targets = [n.lower() for n in names]
    return sorted(n.lower() for n in stats),targets,[r[0].lower() for r in db[59][2]],targets


def summarize_secondary(root,image,sources,output):
    folder, = sources
    exports,targets,fields,_ = secondary(root,image)
    first = packed(root/'analysis/game-mechanisms-rea-v7.json.gz')['runs'][0]
    need(digest((folder/'roots.tsv').read_bytes())==first['seeds'],'same seeds')
    raw = gzip.decompress((folder/'responses.gz').read_bytes())
    bodies,refs,parents = {},{},{}
    for line in raw.splitlines():
        kind,key,rows = json.loads(line)
        n = hx(int(key,16))
        if kind=='procedure_assembly':
            bodies[n] = digest(rows.encode())
            need(first['body'][n][1]==bodies[n],n)
        else:
            need(kind in ('xrefs','procedure_callers'),kind)
            dest = refs if kind=='xrefs' else parents
            dest[n] = sorted({hx(int(v.split(':')[-1],16)) for v in rows})
    need(set(bodies)==set(parents)=={n.upper() for n in targets} and
         set(refs)=={n.upper() for n in targets+fields},'secondary query scope')
    write_summary(output,dict(image=digest(image),raw=digest(raw),seeds=first['seeds'],
                              refs=refs,parents=parents,bodies=bodies))


INIT = [
    ['56E486','4DA020',1],
    ['56DDEE','4C6D00',5],
    ['56DDEE','4CB750',20],
    ['56DDEE','4CAA70',10],
    ['56DDEE','4CAB00',100],
    ['56DDEE','4C9460',10],
    ['56DDEE','4C7BE0',10],
    ['56DDEE','4075E0',70],
    ['56E486','4DA120',1],
    ['56E486','4DA220',1],
    ['56E3CD','4DA2E0',1],
    ['56DE9B','407710',70],
    ['56E3CD','4DA1E0',1],
    ['56E3CD','4DA0E0',1],
    ['56DE9B','4C7C30',10],
    ['56DE9B','4C94E0',10],
    ['56DE9B','4CAB80',10],
    ['56DE9B','4CAB40',100],
    ['56DE9B','4CB790',20],
    ['56DE9B','4C6D40',5],
]



def classify(a,start,bridges):
    """Review labels describe the inspected bodies. No inference of reachability from names."""
    if a in start:
        return '全局对象初始化与清理'
    if a in bridges:
        return {'4E1DA0':'系统槽读取，位读取回写',
                '4E1FA0':'系统槽写入','4E21F0':'场景槽读取'}[a]
    if a in ('437530 4392B0 439350 43A030 449480 44C970 450020 456B60 456B90 4587D0 '
             '45EDC0 45FFE0 460010 4604F0 461660 461BD0 462E10 462E40 467D80 478820 '
             '47E400 47E430 495180 49E850 4BD840 4D9880').split():
        return '空体或常零'
    # Ranges partition the explicit list of 180. Keep direct targets visible for checking.
    groups = [
        ('430730','单位格坐标与地图查询'),('431B30','按阵营汇总短整数'),
        ('432770','脚本绑定与结果4'),('4376B0','窗口通知'),
        ('439520','对象列表与字段辅助'),('43C400','视野范围检查'),
        ('43FD80','地图与绘制接口'),('4447D0','消息、全局字段与清零'),
        ('44E9A0','路径节点辅助'),('450050','格式化与对象字段'),
        ('450A60','驱动器类型检查'),('450D30','回车消息处理'),
        ('453650','战术记录初始化'),('454850','字符串复制'),
        ('456130','脚本计时槽辅助'),('457730','信息与显示辅助'),
        ('4593F0','窗口对象与消息'),('45F9C0','绘制与标题周边'),
        ('466820','记录复制与遍历'),('46A2F0','单位状态与字段'),
        ('46BF70','单位位置与效果记录'),('4721D0','格差、方向与邻域搜索'),
        ('47CB60','单位行为与命令筛选'),('481D00','按组恢复与落点搜索'),
        ('4886C0','攻击、数值与效果投递变体'),('48A050','效果检查与计算'),
        ('48E1F0','单位命令号检查'),('492D90','状态清除与资源投递变体'),
        ('493250','事件节点分配与入队'),('498EA0','脚本工作区与单位命令辅助'),
        ('49DC20','单位列表统计'),('4B8660','界面绘制'),
        ('4DFB20','技能与状态参数检查'),('504ED0','任务退出调用504E10')]
    return next(label for end,label in groups if a<=end)


def storage_table(db,edges):
    out = {(a,b) for a,pc,op,b in edges}
    rows = []
    for op in range(92,108):
        row = db[5][2][op]
        section,k = divmod(op-92,4)
        to = ('4E1DA0','4E1FA0','4E21F0','4E2480')[section]
        need(row[0]==op and (row[3],to) in out,(op,row[3],to))
        label = ('系统读','系统写','场景读','场景写')[section]
        base = ('7F7C18','7F7D18','7F7E18','7F7F18')[k] if section<2 else (
            '7F8020+场景×B0+'+('00','28','50','78')[k])
        n = (64,128,256,2048)[k] if section<2 else (10,20,40,320)[k]
        rows.append([op,row[1],label,row[3],to,(32,16,8,1)[k],n,base,sum(row[4:10]),
                     '回写整字' if op==95 else '不回写' if section%2==0 else '先清后置' if k==3 else '写低位'])
    need([r[-2] for r in rows]==[0]*4+[13,8,6,7,14]+[0]*7,'VM storage counts')
    return ['脚本存储','编号 旧名提示 实际操作 处理器 访问函数 位宽 槽数 基址 全包记录 作用',rows,[2,5],
            '全包记录含异常段。16位、8位读有符号扩展，位号从最高位起算。用原处理器逐槽写后读，5,772组，场景用45、-1或65535。95读后整字仅余0或1，发行包未检出95。']



def coverage_tables(image,db,stats,owners,edges,missed,ind,refs,records):
    import re
    main,support,extra,cold,rest = perimeter(db,stats,edges)
    prior = {r[0]:r for r in db[20][2]}
    old = {r[0] for r in db[42][2]}
    groups = {a:name for name,items in zip(
        ['工作体直达','登记与启动','回调与数组','原445内','补查180'],[main,support,extra,cold,rest]) for a in items}
    need(len(groups)==2249 and sum(map(len,[main,support,extra,cold,rest]))==2249,'interval')
    need(set(map(hx,ind))==({r[0] for r in db[43][2]}|{r[1] for r in db[51][2]}) &
         {hx(n) for n in ind} and len(ind)==1245,'indirect sites')
    need(Counter(r[1] for r in db[55][2] if '42D000'<=r[8]<='5063A0' and r[2]=='无执行记录')==
         {'导入表具名':70,'固定槽未定':12,'适配器标注':2,'地图·绘制接口':87,'地图·接口参数':2},
         'unsampled sites')
    need(len(owners)==533462 and len(edges)==16892 and len({r[1] for r in missed})==8,'disassembly')
    inner = defaultdict(set)
    for a,_,_,b in edges:
        inner[a].add(b)
    def follow(seeds):
        seen = set()
        work = list(seeds)
        while work:
            a = work.pop()
            if a not in seen:
                seen.add(a)
                work.extend(inner[a]-seen)
        return seen
    start = follow({b for a,b,_ in INIT if a in ('56E486','56E3CD')})&rest
    bridges = follow(main|support|extra)&rest
    need(len(start)==20 and bridges=={'4E1DA0','4E1FA0','4E21F0'},'more roots')
    for a in rest:
        need(a in refs['refs'] and a in refs['parents'] and a in refs['bodies'],a)
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    retmap = defaultdict(set)
    for pc,names in owners.items():
        if rest.isdisjoint(names):
            continue
        off = pc-0x400000
        _,size,op,arg = next(md.disasm_lite(image[off:off+15],pc))
        if op=='call':
            retmap[pc+size].update(names)
    supported = defaultdict(set)
    evidence = Counter()
    for route in records:
        for *_,ctx,chain in route['data']['frames']:
            ip = struct.unpack_from('<I',bytes.fromhex(ctx),184)[0]
            points = [('EIP',owners.get(ip,()))]
            points.extend(('return',retmap.get(c[2],())) for c in chain)
            for kind,keys in points:
                for name in rest.intersection(keys):
                    need(len(keys)==1,'ambiguous saved frame')
                    supported[name].add(route['id'])
                    evidence[name,kind] += 1
    need(evidence=={('43FD80','EIP'):4,('43FD80','return'):18,('450D30','return'):1},'extra frames')
    census,focused = [],[]
    for a,(how,size) in stats.items():
        section = groups.get(a,'原445外段' if a in old else '区间外')
        census.append([a,how,size,section,prior[a][1],len(inner.get(a,())) if a<='5063A0' else ''])
        if a not in rest:
            continue
        callers,links = refs['parents'][a],refs['refs'][a]
        raw = [hx(0x400000+m.start()) for m in re.finditer(re.escape(struct.pack('<I',int(a,16))),image)]
        kind = ('启动与清理' if a in start else '跨区直达' if a in bridges else
                '虚表同值' if a in ('43A030','504ED0','450D30','459350') else
                '仅数据同值' if a in ('450020','450050') else
                '有直接上游' if callers else '有引用' if links else '未定位上游')
        focused.append([a,kind,size,' '.join(callers),' '.join(links),' '.join(raw),
                        ' '.join(sorted(inner[a])),' '.join(sorted(supported.get(a,()))),prior[a][1],classify(a,start,bridges)])
    need(sum(not any(r[3:5]) for r in focused)==137 and
         sum(bool(r[5]) for r in focused)==16,'perimeter reference counts')
    need(dict(supported)=={'43FD80':set('ABCD'),'450D30':{'B'}},'archived frame evidence')
    print('perimeter',Counter(r[1] for r in focused),dict(supported))
    return [
        ['全表反查','入口 REA结果 指令数 核查分组 二版归类 独立下游数',census,[3,1,4],
         '全表与缩小入口集按首址核验。首址冲突保留空缺。42D000–5063A0单列。工作体直达只追区间内直接边，含工作体本身。下游计数限401000–5063A0，含外部直接目标。'],
        ['补查入口','入口 线索 指令数 REA调用者 REA引用 绝对同值 直接下游 留存现场轮次 二版归类 代码用途',focused,[1,9,7,8],
         '180项在原445项之外。扫描映像小端同值与四轮保留帧，帧未专为这180项留取。空白不证明不可达。调用者可能本身未接通。'],
        ['补回调用','起点 指令 种类 目标',sorted(missed),[0,3],
         '独立展开跳表后发现8个REA全表未收录的调用位置。411CEA由两个入口共享。另七处均由存读分派到439E30。'],
        ['启动回调','间接点 目标 次数',INIT,[0],
         '隔离执行56E2C4和退出片段。转存三个登记目标，模拟系统登记，清理时倒序取回。数组的次数按连续原指令边计。不是启动现场抽样。'],
    ]



def summarize_native(folder,output):
    """C also used the recorded guest-side start and march after the initial wait."""
    supplement = [[4160,16,0,[512,487],0],
                  [4160,16,2678,[249,0,[12,27],[400,440]],[248,0,[255,255],[400,440]],
                   [0,0,[9,169],[304,2712]],[14,0,[7,171],[240,2744]],[75,92],[583,513],20,[812,635],[400,303],2804]]
    runs = []
    for key,name in [('C','end2'),('D','long2')]:
        src = folder/(name+'-native.gz')
        data = packed(src)
        runs.append(dict(id=key,sha=digest(src.read_bytes()),data=data,
                         supplement=supplement if key=='C' else [[4908,16,54103,[512,487],54103]]))
    need(runs[0]['data']['pid']==4160,'C guest supplement')
    write_summary(output,dict(qualification=runs[0]['data']['qualification'],runs=runs))


def updated_tables(root,image,db,native):
    if __package__:
        from .mechanism_transition import traces, monitored, read32
    else:
        from mechanism_transition import traces, monitored, read32
    c,d = (r['data'] for r in native['runs'])
    need([r['id'] for r in native['runs']]==['C','D'] and
         c['game']['timeout']==16 and c['game']['post']==[9,16] and
         d['game']['stopped']==1 and d['game']['post']==[9,10,16,1] and
         c['game']['before']==d['game']['before'] and c['game']['before']['original_saves']==56
         and d['states'][-1][2][:2]==[1,[15,4]],'last week')
    targets,body,internal = monitored(root,image)
    hits = Counter()
    for route in native['runs']:
        run = route['data']
        need([r[0] for r in run['slots']]==targets['slots'],'slots')
        for state,index,ms,tid,ctx,chain in run['frames']:
            need(read32(bytes.fromhex(ctx),184) not in body,'new body hit')
            hits.update((route['id'],internal[ret],hx(ret)) for _,_,ret in chain if ret in internal)
    print('residual',hits)
    need(hits=={('C','8495E3','8496B1'):126,('D','8495E3','8496B1'):93},'residual returns')
    v6 = packed(root/'analysis/game-mechanisms-rea-v6.json.gz')
    timeline,witnesses,bywork,observed = traces(image,db,v6,native,final_week=True)
    init,live = defaultdict(set),defaultdict(set)
    for a,b,_ in INIT:
        init[a].add(b)
    for a,key,*_ in witnesses:
        live[a].add(key)
    sites = []
    for pc,kind,last,_,old,_,_,_,owner,operand in db[55][2]:
        now = '实到目标' if pc in init else (
            '未取连续目标' if last=='无执行记录' and pc in observed else last)
        change = '首次有记录' if now!=last and last=='无执行记录' else '新增目标证据' if now!=last else ''
        sites.append([pc,kind,now,change,old,' '.join(sorted(live[pc])),
                      ' '.join(sorted(init[pc])),last,owner,operand])
    tasks = []
    for vt,title,entry,end,status,runs,origin in db[58][2]:
        new = ' '.join(sorted(bywork.get(vt,())))
        label = '已有' if status!='未见' else '新增' if new else '未见'
        tasks.append([vt,title,entry,end,label,runs,new,origin])
    print('sites',Counter(r[2] for r in sites),'new',[r[:4] for r in sites if r[3]])
    need(Counter(r[2] for r in sites)=={'实到目标':780,'未取连续目标':374,'无执行记录':2321}
         and (len(observed),len(timeline),len(witnesses))==(67,25,667)
         and {r[2] for r in tasks if r[4]=='新增'}=={'444330','44D560'},'seventh coverage')
    print('tasks',Counter(r[4] for r in tasks),[r[2] for r in tasks if r[4]=='新增'])
    return [
        ['末周时间线',db[56][1],timeline,[0,3],
         'C 经设置及多人页面返回标题，D 直接读同一原版档。D 末周败北回标题。时间从采样线程启动算起。相邻截面可能跨过多个状态。点击截面查对应原生现场。'],
        ['末周现场',db[57][1],witnesses,[1,2,6,8,10],
         '原生现场按轮次和序号索引。只认同一线程虚表和相邻返回点一致的任务。栈抽样不代表完整调用序列。'],
        ['四轮任务','虚表 任务 工作体 析构 变化 六版轮次 七版轮次 登记来源',tasks,[4,6],
         '已有包含五版记录。任务补查表逐项说明第六版尚缺现场的11个工作体。'],
        ['七版间接点','指令地址 归类 累计证据 变化 AB轮 CD轮 隔离回调 六版证据 所属 操作数',sites,[3,2,5,1],
         '点击地址回查第六版，CD轮和隔离目标分别链接到末周现场、启动回调。实到目标指有连续指令记录，含隔离测试。'],
    ]


NEW = 'E20 E21 E22 E23 F20 F21 F22 F23 G13 G14 G15 I13'.split()
UPDATED = 'A02 A03 A05 E08 F17 G04 G06 G07 G08 H10'.split()


def interior_table(image,db,owners):
    """Check ordinary direct transfers, fall-through and little-endian values at any offset."""
    import re
    fifth = {r[0] for r in db[42][2]}
    seventh = {r[0] for r in db[72][2] if r[1]=='未定位上游'}
    cold = fifth|seventh
    body = {p:labels[0] for p,labels in owners.items() if cold.intersection(labels)}
    need(len(cold)==575 and len(body)==39271 and all(len(owners[p])==1 for p in body),'cold bodies')
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    def decode(p):
        return next(md.disasm_lite(image[p-0x400000:p-0x400000+15],p),None)
    direct,fall = defaultdict(list),defaultdict(list)
    for pc,labels in owners.items():
        off = pc-0x400000
        b = image[off]
        if b in (0xe8,0xe9,0xeb,0x0f) or 0x70<=b<=0x7f or 0xe0<=b<=0xe3:
            if b==0x0f and not 0x80<=image[off+1]<=0x8f:
                continue
            n = 6 if b==0x0f else 5 if b in (0xe8,0xe9) else 2
            to = pc+n+struct.unpack_from('<i' if n>=5 else '<b',image,off+(2 if n==6 else 1))[0]
            if to in body and body[to] not in labels:
                direct[body[to]].append(hx(pc))
    for pc,a in body.items():
        for pre in range(pc-15,pc):
            if pre not in owners or a in owners[pre]:
                continue
            ins = decode(pre)
            if (ins and pre+ins[1]==pc and
                    not ins[2].startswith(('ret','iret','jmp','int','ud2','hlt'))):
                fall[a].append(hx(pre))
    need(not direct and not fall,'unexpected inbound branch')
    tables = defaultdict(set)
    for a,_,_,tab,*_ in db[21][2]+db[25][2]:
        if a in cold and re.fullmatch('[0-9A-F]{6}',tab):
            here = int(tab,16)
            while here+4<=0x400000+len(image) and here>=0x400000:
                target = struct.unpack_from('<I',image,here-0x400000)[0]
                if body.get(target)!=a:
                    break
                tables[a].add(here)
                here += 4
    hits = defaultdict(list)
    # The input is a memory-layout image with base 400000. Include unaligned words.
    need(min(body)>=0x400000 and max(body)<0x850000,'address range')
    for m in re.finditer(rb'(?=..[\x40-\x84]\x00)',image,flags=re.S):
        dest = struct.unpack_from('<I',image,m.start())[0]
        if dest in body:
            hits[body[dest]].append((m.start()+0x400000,dest))
    counts = Counter(body.values())
    rows = []
    for a in sorted(cold):
        raw = hits.get(a,[])
        cases = sum(site in tables[a] for site,_ in raw)
        code = [(p,d) for p,d in raw if p in owners and p not in tables[a]]
        notes = []
        for p,d in code:
            ins = decode(p)
            if ins:
                notes.append(f'{hx(p)} {ins[2]} {ins[3]}')
        rows.append([a,'原445' if a in fifth else '补查130',counts[a],
                     len(direct[a]),len(fall[a]),len(raw),cases,len(code),'、'.join(notes),
                     ' '.join(f'{hx(p)}→{hx(d)}' for p,d in raw if p not in tables[a])])
    print('interior',[(kind,[sum(r[i] for r in rows if r[1]==kind) for i in (2,3,4,5,6,7)]) for kind in ('原445','补查130')])
    return ['函数内部入口','入口 范围 主体指令 外部直接边 外部顺序边 映像同值 内部跳表 其余在指令首 同址反汇编 非本表同值位置及目标',
            rows,[1,5,6,7],
            '只算源函数不同的常见无前缀直接转移和可能顺序进入。对全部主体指令查映像内小端同值，含非对齐数据和机器码。跳表从已知表首连续取本函数地址。数字同值不能证明存在指针或执行。']


def provenance(root,db):
    """Find source annotations which refer to addresses outside the known roots."""
    from bisect import bisect_right
    import re
    exports = sorted(r[0] for r in db[71][2] if r[0]<='5063A0')
    isolated = {r[0] for r in db[72][2] if r[1]=='未定位上游'}
    residual = {r[0] for r in db[42][2]}
    matches = []
    for folder in ['prototype/sim','prototype/ui','native/core']:
        for path in sorted((root/folder).rglob('*')):
            if path.suffix not in ('.gd','.cpp','.h','.hpp') or 'tests' in path.parts:
                continue
            for no,line in enumerate(path.read_text(encoding='utf8').splitlines(),1):
                for token in re.finditer(r'(?<![\w])(?:0x|00)?(4[0-9A-Fa-f]{5})(?![\w])',line):
                    pc = token[1].upper()
                    if pc<exports[0]:
                        continue
                    a = exports[bisect_right(exports,pc)-1]
                    if a not in isolated|residual:
                        continue
                    area = '寻路' if folder=='native/core' else '技能'
                    matches.append([a,pc,area,str(path.relative_to(root).as_posix()),no,line.strip()])
    need(len(matches)==14 and {r[0] for r in matches}==
         set('4385A0 4387F0 439520 484080 4843A0 485BD0 485ED0 4864B0'.split()),'annotation review')
    pairs = []
    for no,fx,base,width in [(29,3032,10,10),(31,2034,60,20),(48,2035,130,75),
                             (55,3066,0,0),(57,3069,0,0),(59,3073,92,23)]:
        draws = 4 if width else 3
        for roll in range(128):
            seed,values = roll<<16,[]
            for _ in range(2):
                amount = base+((seed>>16)&32767)%width if width else 0
                values.append(-amount if no==59 else amount)
                for _ in range(draws):
                    seed = (seed*0x48d159e1+1)&0xffffffff
            pairs.append([no,roll,fx,*values,draws*2,f'{seed:08X}'])
    return [
        ['重制注释','原入口 原标注 领域 文件 行号 原文',matches,[2,0],
         '在prototype/sim、prototype/ui和native/core的非测试源码中查找4开头的六位原地址。区间内偏移按前一导出归组。这里没有查到原版上游，不能以注释证明原版实际调用，也不表示对应移植都错。'],
        ['双目标','技能 初始高位 投递特效 第一笔 第二笔 随机次数 最终种子',pairs,[0,1],
         '482B50进入488BC0。两个合格目标放在同一格，属性字节100，59号用敌方。初始种子为第二列左移16。记录入队前有符号值和末种子，模拟46BEB0返回，未模拟演出或最终扣血。另见效果投递。'],
    ]


def seventh_review(root,image,db,rows):
    if __package__:
        from .mechanism_gap7 import gap_tables
        from .mechanism_damage7 import damage_tables
        from .mechanism_entry7 import entry_tables
        from .mechanism_vm7 import vm_tables
    else:
        from mechanism_gap7 import gap_tables
        from mechanism_damage7 import damage_tables
        from mechanism_entry7 import entry_tables
        from mechanism_vm7 import vm_tables
    docs = (root/'docs/game_mechanisms.md').read_text(encoding='utf8')
    def load(stem):
        path = root/f'analysis/game-mechanisms-{stem}-v7.json.gz'
        need(digest(path.read_bytes()) in docs,stem+' digest')
        return packed(path)
    sweep,refs,native = map(load,('rea','refs','native'))
    full = sweep['runs'][0]
    need(len(db)==66 and refs['image']==digest(image) and refs['seeds']==full['seeds'] and
         all(full['body'][k][1]==v for k,v in refs['bodies'].items()),'input')
    owners,stats = decode_report(root,image,db,sweep)
    edges,missed,ind = walk(image,db,owners)
    prev = packed(root/'analysis/game-mechanisms-native-v6.json.gz')
    tables = coverage_tables(image,db,stats,owners,edges,missed,ind,refs,prev['runs']+native['runs'])
    db[0][2] = rows
    revised = [r for r in rows if r[0] in NEW+UPDATED]
    need(len(revised)==len(NEW)+len(UPDATED),'review rows')
    db.extend([
        ['七版规则',db[0][1],revised,[4,1,3],
         '新增12项，修订10项。点击「机制」查完整清单。差异判定限定于所列源码路径。以下实测含原版隔离测试，不能单凭隔离结果认定正常可触发。'],
        *updated_tables(root,image,db,native),*tables,
        *entry_tables(root,image,db),*gap_tables(root,image,db),*damage_tables(image),*vm_tables(root,image,db),
        storage_table(db,edges)
    ])
    db.extend(provenance(root,db))
    db.append(interior_table(image,db,owners))
    need(len(db)==99,'tabs')
    for title,headers,data,filters,_ in db[66:]:
        n = len(headers.split())
        need(data and max(filters)<n and all(len(r)==n for r in data),title)
    return db
