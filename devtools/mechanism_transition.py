"""Sixth inventory. Match REA frame boundaries with native snapshots of the saved route."""
from collections import Counter, defaultdict
import json
import gzip
import struct
from itertools import accumulate
from capstone import Cs, CS_ARCH_X86, CS_MODE_32
import subprocess

if __package__:
    from .mechanism_runtime import hx, need, digest, packed, write_summary
else:
    from mechanism_runtime import hx, need, digest, packed, write_summary


def manifest(root,image):
    src = subprocess.check_output(['git','show','c90606bf:docs/game_mechanisms.html'],cwd=root).decode()
    db = json.JSONDecoder().raw_decode(src.split('const db=',1)[1])[0]
    exports = {r[0] for r in db[8][2]}
    fields = {r[2] for r in db[47][2]} | {r[5] for r in db[47][2]}
    fields.update(('7A49F4','7A4A00','7E0F04','7F4488','6F4088','618FB8','6190D0','738AF8'))
    fields.update(hx(int(r[9][11:-1],16)) for r in db[43][2] if r[1]=='固定槽未定')
    targets = {r[k] for r in db[47][2] for k in (0,1,3,4)}
    targets.update('4216C0 421850 421D50 421EA0 421F50 422090 422360 439E30 49E2B0 4BAA90 4BAB60 4BD590 4D1960 4D0750 4CE8F0 4CE210 4CE560 4BD210 4BCA40 4BBD40 4D3510 4C00C0 4C1350 4DFc20 490180 48B2E0 48C3D0 4B93C0 48C850 4828A0 4D75A0 4D7720 452CF0'.upper().split())
    need(targets<=exports,targets-exports)
    keys = {r[6] for r in db[43][2] if r[1]=='固定槽未定'}
    def lower(values):
        return sorted(n.lower() for n in values)
    return lower(exports),lower(targets | (keys & exports)),lower(fields),lower(targets)


def summarize(root,image,sources,output):
    run, = sources
    exports,targets,fields,lookups = manifest(root,image)
    seeds = (run/'roots.tsv').read_bytes()
    need(seeds==''.join(f'0x{n}\tfunction\tcheck_{n}\n' for n in exports).encode(),'REA seed hash')
    raw = gzip.decompress((run/'responses.gz').read_bytes())
    bodies,refs,parents = {},{},{}
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    for line in raw.splitlines():
        kind,addr,result = json.loads(line)
        n = hx(int(addr,16))
        if kind=='procedure_assembly':
            lines = result.splitlines()
            need(int(lines[0].split(':')[0],16)==int(n,16),n)
            pcs,calls = [],{}
            for row in lines:
                location,op = row.split(': ',1)
                pc = int(location,16)
                pcs.append(pc)
                if op.startswith('CALL '):
                    _,size,ins,arg = next(md.disasm_lite(image[pc-0x400000:pc-0x400000+15],pc))
                    need(ins=='call',row)
                    calls[hx(pc)] = [hx(pc+size),hx(int(arg,16)) if arg.startswith('0x') else '']
            bodies[n] = [len(lines),digest(result.encode()),calls,
                         [pc-prev for pc,prev in zip(pcs[1:],pcs)]]
        else:
            need(kind in ('xrefs','procedure_callers'),kind)
            dest = refs if kind=='xrefs' else parents
            dest[n] = sorted({hx(int(v.split(':')[-1],16)) for v in result})
    need(sorted(n.lower() for n in bodies)==targets and sorted(n.lower() for n in parents)==lookups and
         sorted(n.lower() for n in refs)==sorted(fields+lookups),'missing results')
    need((len(bodies),len(refs),len(parents))==(202,247,128),'coverage')
    write_summary(output,dict(image=digest(image),raw=digest(raw),seeds=digest(seeds),bodies=bodies,
                              refs=refs,parents=parents))


def read32(data,pos):
    return struct.unpack_from('<I',data,pos)[0]


def traces(image,db,rea,record,*,final_week=False):
    labels = {r[2]:r for r in db[47][2]}
    lookup = {r[0]:r for r in db[43][2]}
    for vt,row in labels.items():
        address = int(vt,16)-0x400000
        need(vt in rea['refs'][row[3]] and
             list(map(hx,struct.unpack_from('<II',image,address)))==row[3:5],vt)
        ctor = row[1]
        start = int(ctor,16)
        constructor = set(accumulate(rea['bodies'][ctor][3],initial=start))
        need(any(int(x,16) in constructor for x in rea['refs'][vt]),ctor)
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    returns = {}
    for pc,row in lookup.items():
        start = int(pc,16)
        off = start-0x400000
        _,size,op,arg = next(md.disasm_lite(image[off:off+15],start))
        need(op==row[7] and arg==row[9],pc)
        if op=='call':
            need(start+size not in returns,pc)
            returns[start+size] = pc
    byret = defaultdict(set)
    for fn,(_,_,calls,_) in rea['bodies'].items():
        for end,_ in calls.values():
            byret[int(end,16)].add(fn)
    names = {r[2]:r[9] for r in db[47][2]}
    witnesses,timeline,bywork = [],[],defaultdict(set)
    observed = set()
    expected = ('e49a6ee351fa4f52a8a70fe9e9f6703d5d2a38507dbcfd39a23ac5ca4d5ef316' if final_week else
                'a013b440046834c6693c8cb5be0217359da1a2558a7e7751e8da9bbdacbd4c7d')
    date0,screens = ([15,4],[1,3,1,14,1,13,9]) if final_week else ([4,2],[1,13,9,16])
    for route in record['runs']:
        key,run = route['id'],route['data']
        game = run['game']
        need(run['exe']=='030dca584a3a0b20751a72609f7acc823e8d79d820cebf1fcde8be6a791a9df7' and
             run['text']==digest(image[0x1000:0x192000]) and run['save']==game['save_sha256']==expected,'native image or save')
        need(not run['errors'] and game['before']==game['after'] and game['school_date']==date0 and
             game['screens']==([1,13,9] if final_week and key=='D' else screens),key)
        need(run['qualification']==record['qualification'],key)
        groups = []
        for state,(index,ms,params,main,group,mgr) in enumerate(run['states']):
            if state:
                need(index>run['states'][state-1][0] and ms>=run['states'][state-1][1],key)
            selector,date,back,_,map_id,*extra = params
            objects = {ptr:(bucket,bytes.fromhex(head),bytes.fromhex(table)) for bucket,ptr,head,table in group}
            need(len(objects)==len(group),key)
            visited,current,threads = set(),[],{}
            for b in range(32):
                ptr = read32(bytes.fromhex(mgr),b*8)
                while ptr:
                    need(ptr not in visited and ptr in objects,key)
                    visited.add(ptr)
                    bucket,head,table = objects[ptr]
                    vt = read32(head,0)
                    need(b==bucket and read32(head,8)==main+0x64 and
                         image[vt-0x400000:vt-0x400000+8]==table,(key,state,hx(vt)))
                    tid = read32(head,36)
                    name = hx(vt)
                    current.append(f'{name} {names.get(name,"基类或过渡")} T{tid}')
                    if tid:
                        threads[tid] = name
                    ptr = read32(head,12)
            need(visited==objects.keys(),'scheduler list')
            groups.append(threads)
            timeline.append([key,state,ms,selector if selector!=0xffffffff else -1,
                             '/'.join(map(str,date)),map_id,'、'.join(current),
                             ' / '.join(map(str,extra[:2])),extra[2] if extra else '',
                             back if back!=0xffffffff else -1,''])
        linked = defaultdict(set)
        for no,(state,index,ms,tid,ctx,chain) in enumerate(run['frames']):
            raw = bytes.fromhex(ctx)
            need(len(raw)==716 and run['states'][state][0]<=index and
                 (state+1==len(groups) or index<run['states'][state+1][0]),key)
            bp,ip,sp = struct.unpack_from('<II8xI',raw,180)
            vt = groups[state].get(tid,'')
            def add(pc,kind,ret='',candidate=''):
                witnesses.append([pc,key,state,no,ms,tid,kind,ret,vt,candidate,lookup[pc][2]])
                observed.add(pc)
            if hx(ip) in lookup:
                add(hx(ip),'EIP')
            for j,(frame,up,ret) in enumerate(chain):
                need(frame==bp and sp<=bp<sp+0x100000 and bp<up<bp+0x100000,'linked return')
                bp = up
                if ret not in returns:
                    continue
                pc = returns[ret]
                candidate = ''
                if j and pc=='421F88' and vt in labels:
                    actual = labels[vt][3]
                    if byret[chain[j-1][2]]=={actual}:
                        candidate = actual
                        linked[state].add(actual)
                        bywork[vt].add(key)
                add(pc,'相邻栈与虚表' if candidate else '返回链',hx(ret),candidate)
        for i in range(len(groups)):
            timeline[len(timeline)-len(groups)+i][-1] = ' '.join(sorted(linked[i]))
    print('natural',len(observed),'new',sorted(n for n in observed if lookup[n][2]=='无执行记录'),
          'task bodies',sorted(bywork),'states',len(timeline),'witnesses',len(witnesses))
    return timeline,sorted(witnesses),bywork,observed


def monitored(root,image):
    """Rebuild exactly the monitored sets, including calls internal to the 445 bodies."""
    prev = packed(root/'analysis/game-mechanisms-rea-v5.json.gz')
    old = packed(root/'analysis/game-mechanisms-rea-v4.json.gz')['runs'][0]
    body = {pc:key for key in prev['functions']
            for pc in accumulate(old['pc_deltas'][key],initial=int(key,16))}
    sites = {int(key,16) for key in prev['sites']}
    need(len(body)==23381 and len(sites)==3475 and not body.keys() & sites,'monitor coverage')
    pcs = sorted(sites | body.keys())
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    slots,returns,internal = set(),[],{}
    for pc in pcs:
        _,size,op,arg = next(md.disasm_lite(image[pc-0x400000:pc-0x400000+15],pc))
        if op=='call':
            returns.append(pc+size)
            if pc in body:
                internal[pc+size] = body[pc]
        if op in ('call','jmp') and arg.startswith('dword ptr [0x') and int(arg[11:-1],16) in range(0x592000,0x592480):
            slots.add(int(arg[11:-1],16))
    need(len(internal)==1605 and len(returns)==5040 and len(slots)==267,'monitor sets')
    return dict(pcs=pcs,returns=returns,slots=sorted(slots)),body,internal


def fixed_slots(db):
    slots = defaultdict(list)
    for row in db[43][2]:
        if row[1]=='固定槽未定':
            slots[int(row[9][11:-1],16)].append(row[0])
    return slots


def check_native(root,image,db,rea,record):
    targets,body,internal = monitored(root,image)
    a,b = [r['data'] for r in record['runs']]
    fixed = record['fixed']
    need([r['id'] for r in record['runs']]==['A','B'] and
         not a['complete'] and a['game']['post']==[11,12,6] and
         b['complete'] and b['game']['post']==[11,12,6,7,6,8,6,9] and
         b['game']['returned']==[4,3] and a['game']['before']==b['game']['before'] and
         b['game']['before']['original_saves']==56,'route')
    need(fixed['pid']==b['pid'] and fixed['selector']==16 and fixed['text']==b['text'] and
         fixed['qualification']==record['qualification'],'slot window')
    for run,count in [(a,105),(b,120)]:
        need([r[0] for r in run['slots']]==targets['slots'],'slot order')
        hits = Counter()
        for state,index,ms,tid,ctx,chain in run['frames']:
            need(read32(bytes.fromhex(ctx),184) not in body,'new body hit')
            hits.update((internal[ret],hx(ret)) for _,_,ret in chain if ret in internal)
        need(hits=={('8495E3','8496B1'):count},'new return into residual set')
    slots = fixed_slots(db)
    need(len(slots)==65 and sorted(slots)==[r[0] for r in fixed['slots']],'unresolved slots')
    first,second = dict(a['slots']),dict(b['slots'])
    samples = []
    for addr,v in fixed['slots']:
        pcs = slots[addr]
        need(set(pcs)<=set(rea['refs'][hx(addr)]),'REA slot xref')
        need(v not in body and first.get(addr) not in body,'new slot target')
        early = late = ''
        if addr in first:
            early,late = hx(first[addr]),hx(second[addr])
            need(second[addr]==v,'B slot changed')
            kind = '两次启动相同' if first[addr]==v else '两次启动不同'
        else:
            kind = '战术时为零' if v==0 else '仅战术时取值'
        samples.append([hx(addr),kind,len(pcs),early,late,hx(v),' '.join(pcs)])
    need(Counter(r[1] for r in samples)=={'两次启动相同':24,'两次启动不同':26,
         '战术时为零':12,'仅战术时取值':3} and sum(r[2] for r in samples)==130,'fixed observations')
    return samples


def union_rows(db,hand,witnesses,tests):
    native,new = defaultdict(set),defaultdict(set)
    past = {r[0]:r[2] for r in hand[0][2]}
    for pc,tgt,*_ in hand[0][2]:
        if tgt:
            new[pc].add(tgt)
    for *_,edges in tests['exits']:
        for pc,tgt,_ in edges:
            new[pc].add(tgt)
    for pc,key,*_ in witnesses:
        native[pc].add(key)
    rows = []
    for r in db[43][2]:
        pc,kind,old = r[:3]
        targets = set(r[12].split()) | new.get(pc,set())
        if targets:
            current = '实到目标'
        elif native[pc] or pc in past:
            current = '未取连续目标'
        else:
            current = old
        delta = ('首次有记录' if old=='无执行记录' else '补到连续目标') if current!=old else ''
        rows.append([pc,kind,current,delta,' '.join(sorted(native[pc])),past.get(pc,''),
                     ' '.join(sorted(new.get(pc,()))),old,r[6],r[9]])
    need(Counter(r[2] for r in rows)=={'实到目标':778,'未取连续目标':371,'无执行记录':2326},'v6 union')
    need(sum(map(len,new.values()))==10 and set(new)=={'4BD6BA','4D1B1A','56DE9B'} and
         not {v for t in new.values() for v in t} & {r[0] for r in db[42][2]},'added targets')
    return sorted(rows,key=lambda r:(not r[3],not r[4],r[0]))


def sixth_review(root,image,db):
    if __package__:
        from .mechanism_handoffs import handoff_tables
        from .mechanism_sources import source_tables
    else:
        from mechanism_handoffs import handoff_tables
        from mechanism_sources import source_tables
    docs = (root/'docs/game_mechanisms.md').read_text(encoding='utf8')
    def verified(stem):
        path = root/f'analysis/game-mechanisms-{stem}-v6.json.gz'
        need(digest(path.read_bytes()) in docs,stem+' digest')
        return packed(path)

    rea,native,tests,_ = map(verified,('rea','native','tests','handoff'))
    need(len(db)==54 and rea['image']==tests['image']==digest(image),'source')
    slots = check_native(root,image,db,rea,native)
    timeline,witnesses,bywork,observed = traces(image,db,rea,native)
    hand = handoff_tables(root,image,db)
    sites = union_rows(db,hand,witnesses,tests)
    old = {r[2] for r in db[52][2] if r[0]=='421F88'}
    tasks = []
    for vt,r in sorted({r[2]:r for r in db[47][2]}.items()):
        live = ' '.join(sorted(bywork.get(vt,())))
        grade = ('已有' if r[3] in old else '新增') if live else '未见'
        tasks.append([vt,r[9],r[3],r[4],grade,live,
                      '、'.join(t[8] for t in db[47][2] if t[2]==vt)])
    need((len(tasks),len(bywork),len(timeline),len(witnesses),len(observed))==(23,12,33,726,62)
         and {r[2] for r in tasks if r[4]=='新增'}=={'4D9D50','4BD660','4C1AA0','49F4E0'},'tasks')
    exits,routes = [],[]
    for nxt,pending,request,base,steps,edges in tests['exits']:
        role = '单场战果' if nxt==10 else '剧情'
        order = '清理后请求' if nxt==10 else '只清理' if nxt==-1 else '请求后清理'
        exits.append([role,nxt,order,pending,request,hx(base),steps,
                      '、'.join(f'{a}→{b} ×{c}' for a,b,c in edges)])
    for month,x,y,request,args,actual,skips in tests['routes']:
        role = '总战果' if month else '准备'
        routes.append([role,f'{month}/4' if month else '',x,y,request,args[0] if args else '',
                       *actual,*(['',''] if not month else []),' '.join(skips)])
    sources = tests['sources']
    need(sum(sources['templates'].values())==6376 and sources['preset_tests']==800,'status')
    revisions = [r for r in db[0][2] if r[0] in ('D10','E09','E10','E15','G07','I04')]
    db.extend([
        ['交接复核',db[0][1],revisions,[4,1,3],
         '第六版更新 6 项。B 从 4 月第 2 周读档，到第 3 周回校。A 止于战后剧情。原生快照、历史隔离与新探针分别列证。'],
        ['累计间接点','指令地址 归类 累计证据 变化 原生轮次 交接档案 新增连续目标 五版证据 所属 操作数',sites,[3,2,4,1],
         '点击地址查第五版底表，点击轮次查原生现场，点击交接档案查旧测试。累计 1,149 处有记录，其中 778 处有隔离连续目标。新记录不等于新玩法。'],
        ['回校时间线','轮次 截面 毫秒 选择 月/周 地图 登记任务与线程 进度/总数 待处理 剧情返回 栈支持工作体',timeline,[0,3],
         '毫秒以采样线程启动为基准。选择和待处理是请求字段，可能先于任务替换。截面和现场序号从 0 开始，A 没有最后新增的进度与待处理字段。点击截面查同轮现场。'],
        ['原生现场','间接点 轮次 截面 现场 毫秒 线程 依据 返回地址 登记虚表 栈支持工作体 五版证据',witnesses,[1,2,6,8,10],
         '每行对应 runs 中该轮 data.frames[现场]。同一栈可有多行，非调用次数。工作体要求同一线程的任务虚表及相邻返回点唯一匹配。点击地址查累计记录。'],
        ['任务实证','虚表 任务 工作体 析构 证据变化 原生轮次 登记来源',tasks,[4,5],
         '26 条登记合并为 23 张虚表。REA 构造引用与映像前两槽均复核过。原生支持 12 个工作体。仅见登记不证明析构发生。'],
        ['固定槽取值','槽地址 样本比较 调用点数 A启动 B启动 B战术 关联指令',slots,[1],
         '未定的 65 个槽对应 130 处调用，均有 REA 引用。零值是现场读数，空白是未采。仅取指针，不能据此确认执行或确定外部接口名称。'],
        ['退出探针','任务 输入或结果 顺序 待处理 选择字段 清理后虚表 指令数 间接点及目标',exits,[0,2],
         '等待后启动，空环境，跳过平台锁。剧情人为给定返回值，单场战果的 10 为输出。-1 未发布请求，6 是初始值。'],
        ['请求分支','任务 月/周 X Y 请求 CH003返回 新进度或模式 MVP 7E11A8 跳过的调用点',routes,[0,4],
         '准备的 X、Y 为进度和总数。总战果的 X、Y 为 7F4491、7F4505，MVP 初值 3。隔离测试保留分支和字段写入，略过外围调用。'],
        *hand,*source_tables(root,image),
        ['状态探针','复制入口 输入效果 绑定值 第2槽 剩余时长',sources['per_site'],[0,1],
         '分段执行复制、工作区绑定及四个读取处。回放 496926，联机 448A30。预置内存，不证明正常获取或外部传输。'],
    ])
    return db


if __name__=='__main__':
    import argparse
    from pathlib import Path
    cli = argparse.ArgumentParser()
    cli.add_argument('--targets',type=Path,required=True,help='new folder for guest sampling lists')
    folder = cli.parse_args().targets
    root = Path(__file__).resolve().parents[1]
    image = (root/'analysis/hermit_game.exe').read_bytes()
    need(digest(image)==packed(root/'analysis/game-mechanisms-rea-v5.json.gz')['image'],'image')
    src = subprocess.check_output(['git','show','c90606bf:docs/game_mechanisms.html'],cwd=root).decode()
    base = json.JSONDecoder().raw_decode(src.split('const db=',1)[1])[0]
    folder.mkdir()
    for key,values in [('targets',monitored(root,image)[0]),('fixed',sorted(fixed_slots(base)))]:
        (folder/(key+'.json')).write_text(json.dumps(values),encoding='ascii')
