"""Fourth inventory. Audit reachability and compare live siblings without touching the game."""
from collections import Counter, defaultdict, deque
from functools import lru_cache
from hashlib import sha256
from itertools import accumulate
import gzip
import json
import re
import struct

from capstone import Cs, CS_ARCH_X86, CS_MODE_32, CS_AC_WRITE
from capstone.x86_const import X86_OP_MEM, X86_OP_IMM

if __package__:
    from .mechanism_review import need, u32
else:
    from mechanism_review import need, u32


def digest(data):
    return sha256(data).hexdigest()


def read16(image,va):
    return struct.unpack_from('<H',image,va-0x400000)[0]


def read32(image,va):
    return u32(image,va-0x400000)


def packed(path):
    return json.loads(gzip.decompress(path.read_bytes()))


def addresses(values):
    return sorted({int(k.split(':')[-1],16) for k in values})


def cfg(image,exports,cohort,tables):
    # Over-approximation. Every other export is allowed to start, even dead code.
    targets = {int(n,16):n for n in cohort}
    switch = {}
    for row in tables:
        vals = [int(x,16) for x in re.findall('→([0-9A-F]{6})',row[-1])]
        if vals:
            switch[int(row[1],16)] = set(vals)
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    md.detail = False
    def code(a):
        return 0x401000<=a<0x592000 or 0x80e000<=a<0x86e000
    work = deque((int(n,16),0) for n in sorted(exports-cohort))
    seen,unresolved,used = set(),set(),set()
    enters = []
    while work:
        a,prev = work.popleft()
        if a in seen or not code(a):
            continue
        # Read only basic blocks, extending across chunk boundaries on demand.
        while code(a) and a not in seen:
            buf = image[a-0x400000:a-0x400000+1024]
            base = a
            for pc,size,op,arg in md.disasm_lite(buf,a):
                if pc in seen or not code(pc):
                    break
                if pc in targets:
                    enters.append((targets[pc],prev))
                seen.add(pc)
                prev = pc
                if op.startswith(('ret','iret')) or op in ('int3','ud2','hlt','int'):
                    break
                if op.startswith(('j','loop')) or op=='call':
                    if arg.startswith('0x'):
                        work.append((int(arg,16),pc))
                    elif pc in switch:
                        used.add(pc)
                        work.extend((t,pc) for t in sorted(switch[pc]))
                    elif re.fullmatch(r'dword ptr \[0x[0-9a-f]+\]',arg):
                        loc = int(arg[11:-1],16)-0x400000
                        if 0<=loc<len(image)-3:
                            value = struct.unpack_from('<I',image,loc)[0]
                            if code(value):
                                work.append((value,pc))
                            else:
                                unresolved.add(pc)
                        else:
                            unresolved.add(pc)
                    else:
                        unresolved.add(pc)
                    if op=='jmp':
                        break
                a = pc+size
            else:
                if a!=base:
                    continue
            break
    return seen,enters,unresolved,used


def from_startup(root,image,names):
    """EIP values and table slots are different levels of evidence."""
    data = (root/'analysis/school-crt-init-probe-v2-20261022.json.gz').read_bytes()
    need(digest(data)=='850b684f76c67e674bc1ba4a79b398bcb18f8b6abb01cda1e4d8908830c07a82','cold snapshots')
    cases = json.loads(gzip.decompress(data))['cases']
    slots,observed = defaultdict(lambda:defaultdict(set)),Counter()
    for index,r in enumerate(cases):
        cap, = r['captures']
        text = cap['source_text']
        need(r['source_sha256']==digest(image) and text['pointer']==0x401000 and
             bytes.fromhex(text['hex'])==image[0x1000:0x192000], 'cold text mismatch')
        at = f"{cap['EIP']:X}"
        observed[at] += 1
        original = cap['original_data']
        raw = bytes.fromhex(original['hex'])
        need(digest(raw)==original['sha256'] and len(raw)==0x20d000,'cold data mismatch')
        for m in re.finditer(rb'(?=(..[\x40-\x86]\x00))',raw,re.S):
            key = f"{int.from_bytes(m[1],'little'):X}"
            if key in names:
                slots[key][original['pointer']+m.start()].add(index)
    need(observed=={'5713C0':2,'49DD70':2,'57B9EA':2,'576F60':2},observed)
    need(set(observed)&names=={'5713C0'} and len(slots)==13,'cold positives')
    for n,hits in slots.items():
        if n=='5858E0':
            need(set(hits)==set(range(0x761b98,0x761bb0,4)) and
                 all(v=={0,2,3,4,6,7} for v in hits.values()),'CRT float dispatch')
        else:
            (slot,indices), = hits.items()
            need(len(indices)==8 and 0x75e450<=slot<=0x75e4f0,'lazy dispatch')
    return slots


def similar(image,entries,names):
    """Structural triage only. Literal and call differences must be checked separately."""
    def bucket(row):
        return tuple(row[:3])+(len(row[3]),len(row[4]))
    groups = defaultdict(list)
    for n,r in entries.items():
        if n not in names and n not in ('415570','837D03'):
            groups[bucket(r)].append(n)
    md = Cs(CS_ARCH_X86,CS_MODE_32)

    @lru_cache(None)
    def shape(n):
        a = int(n,16)
        rows = list(md.disasm_lite(image[a-0x400000:a-0x400000+65536],a,entries[n][0]))
        if (not rows or len(rows)!=entries[n][0] or rows[-1][2]!='ret' or
                any(x[2] in ('int3','ret') for x in rows[:-1])):
            return None
        blocks = []
        for pc,size,op,arg in rows:
            if op.startswith('j') and re.fullmatch('0x[0-9a-f]+',arg):
                arg = str(int(arg,16)-a)
            else:
                arg = re.sub(r'0x[0-9a-f]+|\b[0-9]+\b','?',arg)
            blocks.append((op,arg))
        return tuple(blocks)
    return {n:sorted(k for k in groups[bucket(entries[n])] if shape(n) and shape(k)==shape(n))
            for n in sorted(names)}


def compare_pairs(image,entries):
    # Allow only these field/layout changes plus the two named call substitutions.
    fields = {'0xc':'0x14','0x40':'0x48','0x44':'0x4c','0xa8':'0xb0',
              '0x606910':'0x5ff95c','0x606912':'0x5ff95e'}
    equivalents = {'44F870':'438AD0','44F940':'438BA0','44F680':'4388E0','44E9A0':'437C90',
                   '437280':'4373A0'}
    need(image[0x206910:0x206938]==image[0x1ff95c:0x1ff984],'direction tables')
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    for n,k in equivalents.items():
        def decode(key):
            a = int(key,16)
            return list(md.disasm_lite(image[a-0x400000:a-0x400000+2048],a,entries[key][0]))
        x,y = decode(n),decode(k)
        need(len(x)==len(y)==entries[n][0] and x[-1][2]==y[-1][2]=='ret',n)
        for (pc,w,op,arg),(other,z,op2,arg2) in zip(x,y):
            need(w==z and op==op2,(n,pc))
            if op=='call':
                dst = f'{int(arg,16):X}'
                need(equivalents.get(dst,dst)==f'{int(arg2,16):X}',('call pair',pc))
            elif image[pc-0x400000:pc-0x400000+w]!=image[other-0x400000:other-0x400000+z]:
                mapped = re.sub(r'0x[0-9a-f]+',lambda m:fields.get(m[0],m[0]),arg)
                need(n!='437280' and arg!=arg2 and '[' in arg and mapped==arg2,(n,pc,arg,arg2))


def body_checks(image,full,names):
    """Only REA-decoded instructions belong to a body. Gaps can be other routines."""
    pcs = {n:set(accumulate(full['pc_deltas'][n],initial=int(n,16))) for n in names}
    body = {pc:n for n in names for pc in pcs[n]}
    pointer,relative,rva = defaultdict(list),defaultdict(list),defaultdict(list)
    for m in re.finditer(rb'(?=(..[\x40-\x86]\x00))',image,re.S):
        dst = int.from_bytes(m[1],'little')
        n = body.get(dst)
        if n and m.start()+0x400000 not in range(int(n,16),max(pcs[n])+1):
            pointer[n].append((m.start()+0x400000,dst))
    for lo,hi in ((0x1000,0x192000),(0x40e000,0x46e000)):
        for m in re.finditer(rb'(?=([\xe8\xe9]|\x0f[\x80-\x8f]))',image[lo:hi]):
            j = m.start()+lo+len(m[1])
            pc = 0x400000+lo+m.start()
            dst = 0x400000+j+4+struct.unpack_from('<i',image,j)[0]
            n = body.get(dst)
            if n and pc not in pcs[n]:
                relative[n].append((pc,dst))
    for m in re.finditer(rb'(?=(..[\x00-\x46]\x00))',image,re.S):
        name = f"{int.from_bytes(m[1],'little')+0x400000:X}"
        if name in names:
            rva[name].append(m.start()+0x400000)
    return pcs,pointer,relative,rva


def globals_seen(image,pcs):
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    md.detail = True
    # Fixed references to mutable globals in the game/school state area.
    out = {}
    for n,starts in pcs.items():
        roles = defaultdict(set)
        for pc in sorted(starts):
            ins = next(md.disasm(image[pc-0x400000:pc-0x400000+15],pc))
            for op in ins.operands:
                if op.type==X86_OP_MEM:
                    va = op.mem.disp
                    kind = 'W' if op.access & CS_AC_WRITE else 'P' if ins.mnemonic=='lea' else 'R'
                elif op.type==X86_OP_IMM:
                    va = op.imm
                    kind = 'I'
                else:
                    continue
                if 0x7a2988<=va<0x80e000:
                    roles[kind].add(va)
        if roles:
            out[n]={k:sorted(vals) for k,vals in roles.items()}
    return out


def tag_sources(image,db,hits,seen):
    md = Cs(CS_ARCH_X86,CS_MODE_32)
    own = set()
    for row in db[21][2]+db[25][2]:
        n = row[0]
        if not re.fullmatch('[0-9A-F]{6}',row[3]):
            continue
        start = int(row[3],16)
        labels = set(re.findall('→([0-9A-F]{6})',row[-1]))
        for i in range(len(labels)):
            at = start+4*i
            if f'{read32(image,at):X}' in labels:
                own.add((n,f'{at:X}'))
    for row in hits:
        n,source,dest,kind = row
        a = int(source,16)
        note = ''
        if (n,source) in own:
            reason,note = '函数自身跳表','只指回本体分支'
        elif n=='4E3290':
            reason,note = '模板字段','单位记录 +6 的四个字节'
        elif n=='436850':
            reason,note = '跨指令','428DD0 push eax，随后 push 80000003'
        elif kind=='相对位移':
            reason,note = '指令内部','54AE66 lea edi, [ebp-18h] 的位移字节 E8'
        elif a in (0x862007,0x865c00):
            need(image[a-0x400000:a-0x400000+7]==bytes.fromhex("b8 23 40 00 00 03 c5"),'same bytes')
            reason,note = '无外部解码','若从此处解码为 mov eax, 4023h。未证实边界。'
        elif a in seen or any(p in seen for p in range(a-14,a)):
            reason = '未定'
            for pc in range(a,a-15,-1):
                if pc in seen:
                    op = next(md.disasm(image[pc-0x400000:pc-0x400000+15],pc))
                    if pc<=a<pc+op.size:
                        reason = '跨指令' if a+4>pc+op.size else '指令内同值'
                        note = f'{pc:X} {op.mnemonic} {op.op_str}'
                        break
        else:
            reason = '未定'
        if reason=='未定':
            if not (0x401000<=a<0x592000 or 0x80e000<=a<0x86e000):
                reason = '数据同值'
            else:
                reason = '无外部解码'
        row.extend([reason,note])
    need(Counter(r[4] for r in hits)=={'函数自身跳表':26,'指令内同值':23,'指令内部':1,
         '跨指令':6,'模板字段':5,'数据同值':54,'无外部解码':2},'source accounting')


def graph(root,image,db,runs):
    candidates = {r[0]:r for r in db[27][2] if r[4]=='未见外部引用'}
    names = set(candidates)
    need(digest(' '.join(sorted(names)).encode())==
         'fd06de3cf9cb1e8a7c82c5fd647c539118bf02389e4bea6095db735e0b96f2fe','v3 cohort')
    full,other = runs
    entries = packed(root/'analysis/game-mechanisms-rea-v2.json.gz')['entries']
    exports = {r[0] for r in db[8][2]}
    need(full['seeds']==len(exports)==5927 and other['seeds']==5468 and
         set(full['pc_deltas'])==names,'seed populations')
    seen,enters,unknown,used = cfg(image,exports,names,db[21][2]+db[25][2])
    pcs,pointer,relative,rva = body_checks(image,full,names)
    need(not enters and not any(s&seen for s in pcs.values()),'new incoming path')
    need((len(seen),len(used),len(unknown))==(519863,501,3475),'CFG coverage')
    need(digest(''.join(f'{a:06X}\n' for a in sorted(unknown)).encode())==
         'b0fbf8a7b5b46d967f03053270f70e9365ccac742cbc8efb41053f1b795c407e','indirect sites changed')
    roles = globals_seen(image,pcs)
    need(len(roles)==46 and {n for n,ops in roles.items() if any(a<0x80a3a0 for a in ops.get('W',[]))}
         =={'4A2700','459450'},'review fixed writes')
    need(sum(map(len,pcs.values()))==23638,'body size')
    candidates7 = {n for n,r in candidates.items() if r[1]=='规则候选'}
    need({n for n in candidates7 if pointer[n]}=={'4E3290'} and
         {n for n in candidates7 if rva[n]}=={'436850'} and rva['436850']==[0x428dd0] and
         image[0x28dd0:0x28dd6]==bytes.fromhex('50 68 03 00 00 80'),'candidate references')
    need([src for src,_ in pointer['4E3290']]==
         [read32(image,0x6a7f6c+4*s)+84*(15 if s==1 else 11)+6 for s in (1,51,56,61,66)],
         'template fields')
    need([(a,b) for items in relative.values() for a,b in items]==[(0x54ae68,0x54bb26)] and
         image[0x14ae66:0x14ae69]==bytes.fromhex('8d7de8'),'embedded displacement')
    print('outside CFG',len(seen),'switches',len(used),'other indirections',len(unknown))
    slots = from_startup(root,image,names)
    shapes = similar(image,entries,names)
    compare_pairs(image,entries)
    findings = []
    for name in sorted(names):
        r = candidates[name]
        need(not full['callers'][name] and not full['xrefs'][name] and not other['xrefs'][name]
             and len(pcs[name])==r[8],name)
        note = r[5]
        status = '仅静态线索'
        if name=='5713C0':
            status,note = '实机入口','两轮原生启动均在首条指令前捕获。5714E1 调用游戏主函数 49DD70。'
        elif name in slots:
            status = '冷启动表槽'
            note = ('浮点异常例程，6 个指针在 WinMain 截面已替换。' if name=='5858E0' else
                    '8 份冷启动数据同槽均指到本体，先调 541E46 再经该槽间接转移。未见本体执行记录。')
        elif name in ('44F870','44F940'):
            status,note = '另址同规则','细格版本有上游，已核字段布局和直接调用目标，详见七项对照。'
        elif r[1]=='规则候选':
            status = '候选未接通'
        elif name=='437280':
            status,note = '另址重复','4373A0 的指令与调用目标相同。199 的选图另受开关和回读限制。'
        elif r[1] in ('游戏辅助','游戏诊断'):
            status = '游戏相关'
            note += {'48F150':'同形的 48F100 传 412h。',
                     '48F1A0':'41AEA0 实际转调 41ACF0。',
                     '4963D0':'4577F0 读的是 +117F20。',
                     '4A2D60':'468BC0、4D0750 实际转调别处。',
                     '4E21B0':'4E2720 转调共享区读取。',
                     '4E2440':'4E29A0 转调共享区写入。'}.get(name,'')
        cold = ' '.join(f'{a:X}×{len(v)}' for a,v in slots.get(name,{}).items())
        calls = ' '.join(v[2:].upper() if v.startswith('0x') else v for v in full['callees'][name])
        findings.append([name,status,r[1],r[2] if name!='5713C0' else 'CRT 入口',note,cold,
                         len(pcs[name]),len(shapes[name]),' '.join(shapes[name][:8]),calls,
                         len(pointer[name]),len(relative[name]),len(rva[name])])
    hits = []
    for n in sorted(names):
        for source,dest in pointer[n]+relative[n]:
            hits.append([n,f'{source:X}',f'{dest:X}','绝对同值' if (source,dest) in pointer[n] else '相对位移'])
        hits.extend([n,f'{pc:X}',n,'入口RVA'] for pc in rva[n])
    need(Counter(r[1] for r in findings)=={'实机入口':1,'冷启动表槽':13,'另址同规则':2,
         '候选未接通':5,'另址重复':1,'游戏相关':21,'仅静态线索':416},'residual audit')
    need(sum(bool(r[7]) for r in findings)==116 and
         Counter(r[3] for r in hits)=={'绝对同值':81,'相对位移':1,'入口RVA':35},'raw scan')
    tag_sources(image,db,hits,seen)
    print('459 audit',Counter(r[1] for r in findings),'similar',sum(bool(r[7]) for r in findings),
          'raw',Counter(r[3] for r in hits))
    findings.sort(key=lambda r:(r[1]=='仅静态线索',r[0]!='5713C0',r[1],r[0]))
    return [
        ['459追查','函数 结论 三版分类 用途 证据与限制 冷启动槽×截面 指令数 同形数 同形举例 REA下游 内部同值 相对位移 入口RVA',
         findings,[1,2],'两轮 REA 均无交叉引用，外部遍历未进入本体。同形只比较结构，最多列8个，不代表语义等同。后三列是原字节候选，点击数量可看来源。'],
        ['同值复核','函数 来源地址 命中地址 类型 来源核对 说明',hits,[4,3],
         '原镜像的跨区间同值。仅查命中 REA 指令起点的绝对值、相对转移和函数入口的 RVA。未验证来源边界的数字不能视为调用。'],
        ['固定地址','函数 三版用途 读 写 取址 立即数',[
            [n,candidates[n][2] if n!='5713C0' else 'CRT 入口',
             *[' '.join(f'{a:X}' for a in roles[n].get(k,[])) for k in 'RWPI']]
            for n in sorted(roles)],[1],
         '逐条解码 459 个函数。仅列出含 7A2988 至 80DFFF 固定位移或立即数的 46 个。含索引访问与运行库数据，不涵盖从参数传入的指针和被调函数。']
    ]


def scenario_table(image,db,full):
    def table_name(s):
        at = read32(image,0x60bc78+4*s)-0x400000
        if 0<=at<len(image)-9 and re.fullmatch(rb't[0-9]{4}\.bin\0',image[at:at+10].lower()):
            return image[at:at+5].decode('ascii').upper()
        return ''
    pool = range(400)
    label = {s:table_name(s) for s in pool}
    focus = {'T0080':3,'T0082':6,'T0090':29}
    current = {s:read16(image,0x6ad1d0+42*s) for s in pool}
    after = {s:struct.unpack_from('<h',image,0x2ad1d2+42*s)[0] for s in pool}
    need(max(current.values())<400 and label[108]=='T0008','scene records')
    for name,key in zip(focus,('59A174','59A15C','59A168')):
        source = [0x60bc78+4*i for i in pool if label[i]==name]
        need(source==addresses(full['xrefs'][key]) and len(source)==focus[name],(name,key))
    selected = {i:label[current[i]] for i in pool if label[current[i]] in focus}
    need(Counter(selected.values())==focus and not set(after.values())&selected.keys(),'packet aliases')
    stable = {i for i in selected if current[i]==i}
    need(stable=={80,81,82,83,*range(90,98),99},'self matches')
    for i in stable:
        target = read32(image,0x43247f+4*image[0x32533+i])
        need(target=={80:0x4323c0,82:0x4323cd,83:0x4323cd}.get(i,0x43243c),'objective dispatch')
    rounds = {i:image[0x33bedf+256*i] for i in range(1,101)}
    need(Counter(rounds.values())=={0:66,1:34},'school rounds')
    school,opened,locked = defaultdict(list),defaultdict(list),defaultdict(list)
    for i,n in rounds.items():
        if n:
            school[read16(image,0x73bee0+256*i)].append(i)
    for slot,_,s,_,on,*_ in db[30][2]:
        (opened if on else locked)[s].append(slot)
    def walk(seeds):
        done = set()
        queue = list(seeds)
        while queue:
            i = queue.pop()
            if i not in done:
                done.add(i)
                if after[i]>0:
                    queue.append(after[i])
        return done
    seeds = school.keys()|opened.keys()
    regular = walk(seeds)
    all_slots = walk(seeds|locked.keys())
    need(len(seeds)==50 and len(regular)==75 and all_slots-regular=={199} and
         all_slots&selected.keys()=={199} and current[199]==96,'scene reachability')
    need([r[0] for r in db[32][2] if r[1]=='直接请求' and r[2]==2]==['451841'] and
         all(r[2]!=2 for r in db[32][2] if r[1]=='加载返回值'),'task 2')
    need(all(sum(db[5][2][i][4:10])==0 for i in (156,157)),'unlock commands')
    def fmt(values):
        return ' '.join(map(str,values))
    rows = []
    for i in pool:
        access = ('学校或初始联机' if i in seeds else '正后继' if i in regular else
                  '仅关闭槽' if i in all_slots else '上述来源以外')
        rows.append([i,current[i],after[i],label[i],label[current[i]],
                     '三包' if i in selected else '其他',access,fmt(school[i]),fmt(opened[i]),fmt(locked[i])])
    return ['场景回读','索引 回读号 后继 索引包 回读包 目标包 表内来源 学校模板 初始槽 关闭槽',
            rows,[5,6,4],'每行只装载一次。后继只追正数，-1 为终止标记。学校含被关闭的模板及首场景为 0 的 23 号。表内来源是宽松上界，专用入口另查。空白表示该字段不匹配包名或无该来源。']


def abnormal_paths(data_dir,commands,segments,db,full):
    old = {tuple(r[:3]):r for r in db[29][2]}
    rows = []
    valid = jumps = special = 0
    for n in ('436500','4327E0'):
        need(not set(addresses(full['callees'][n]))&{0x454ab0,0x454af0,0x454bb0},'terminal paths')
    for name in ('T0080','T0082','T0090'):
        folder = data_dir/'TACTICS/SCRIPT'
        data = (folder/(name+'.BIN')).read_bytes()
        need(data==(folder/'BIG5'/(name+'.BIN')).read_bytes(),'mirror')
        for g,i,start,end in segments(data):
            ops = list(commands(data,start,end))
            first = ops[0][0]
            at = {p-first:(op,size) for p,op,size in ops}
            key = name,g,i
            if key not in old:
                valid += 1
                need(ops[-1][1]==19 and name!='T0090','other segment')
                for p,op,size in ops:
                    need(op not in (9,14,15,172),'transfer')
                    if op in (8,11):
                        jumps += 1
                        need(u32(data,p+(16 if op==8 else 4)) in at,'jump boundary')
                    if op==136:
                        special += 1
                        need(u32(data,p+4)==0x20000022,'implicit timer')
                continue
            stop,last = old[key][5:7]
            if name=='T0090':
                gate = '未见常规选包' + ('。0/1 是预检段' if (g,i)==(0,1) else '')
            elif g==1:
                gate = '地图无对应事件号'
            else:
                gate = '该场景目标未选此段'
                need(i not in ({1,2,3,4,5} if name=='T0080' else {1,2,3,4,5,6,10}),key)
            short = [p-first for p,op,size in ops if (op,size)==(30,12)]
            if len(ops)==1:
                need(at=={0:(last,4)},key)
                yes = no = ''
                tail = '独占记录'
            else:
                need(at[0]==(96,12) and at[12]==(8,20),key)
                target = u32(data,first+12+16)
                before = [(off,op) for off,(op,_) in at.items() if 0x20<=off<target]
                bad = next(off for off,op in before if op==100)
                j = before[-1][0]
                dest = u32(data,first+j+4)
                need(at[bad]==(100,12) and at[j]==(11,8) and j+8==target and
                     dest==ops[-1][0]-first and set(op for _,op in before)<={5,97,98,99,100,11},key)
                no = f'+{bad:X} 短100。按标长续读，+{j:X} 跳末条 +{dest:X}'
                if short:
                    need(len(short)==2 and at[target]==(55,8) and at[target+8]==(19,8) and
                         target+16<=min(short)<max(short)<dest,key)
                    yes = f'+{target:X} 55 → +{target+8:X} 19 清理'
                else:
                    need(key==('T0090',0,1) and at[target]==(129,4),key)
                    yes = '直接至 +34 短129'
                tail = f'末条 +{dest:X}'
            rows.append([name,g,i,gate,f'{stop} / {last}',yes,no,
                         ' '.join(f'+{p:X}' for p in short),tail,ops[-1][1]])
    need((valid,jumps,special)==(16,34,4) and len(rows)==len(old)==40,(valid,jumps,special))
    return ['异常路径','包 组 子段 常规门槛 三版停点/编号 条件跳转 顺序分支 短30偏移 末条位置 末号',
            rows,[0,1,9],'偏移相对代码起点。10 段分别控制首个比较结果。跳转后 9 次清理、1 次到短 129，顺序分支 10 次先到短 100。后续只核对声明长度，不执行越界读取。30 个单条段没有条件分支。']


def history_checks(root,image):
    """Positive controls only. An address missing from a partial log is inconclusive."""
    def read(name):
        p = root/'analysis'/name
        if name.endswith('.gz'):
            d = packed(p)
            contract = d['source_contract']
            while 'source_sha256' not in contract:
                contract = contract['parent']
            need(contract['source_sha256']==digest(image),name)
        else:
            d = json.loads(p.read_bytes())
            need(d['source_image_sha256']==digest(image),name)
        return d
    routing = read('battle-region-routing-source-v1-20261024.json.gz')
    admission = read('battle-route-admission-source-v1-20261024.json.gz')['cases']
    def hits(items,*targets):
        return sum(all(r['entries'].get(n) for n in targets) for r in items)
    routes = routing['routes']
    need((len(routes),hits(routes,'0x47d210','0x438ad0'),hits(routes,'0x44f1e0','0x44f680'),
          len(admission),hits(admission,'0x438ad0'))==(5,5,4,22,16),'route history')
    teacher = read('school-teacher-movement-v1-20261006.json')['cases']
    need(len(teacher)==52 and [sum({'0x4a8b50','0x4a2980'}<=set(r[k]['visited_function_entries'])
          for r in teacher) for k in ('movement','reconciliation')]==[30,46],'teacher history')
    course = read('school-course-unlock-v1-20261006.json')['cases']
    steps = [r['visited_function_entries'] for case in course for r in case['steps']]
    need((len(course),len(steps),sum('0x4a2ba0' in s for s in steps),
          sum('0x4a24a0' in s for s in steps))==(15,31,31,15),'course history')
    desk = read('workroom-return-v1-20261002.json')['cases']
    need(len(desk)==4 and all('0x49f6c0' in r['visited_original_addresses'] and
         r['work_task']['news_count']==24 for r in desk),'news history')


def seven_rules(db,full):
    rules = {
        '436850':('共享旗标','436500',
                  '场景 80 目标在 4365F2 读取同一位。设置 3/0 后切换 3/1，经 432100 两次均读到对应值。',
                  '教学目标读取同一位，未见调用这个包装。常规首次进入教学仍缺入口。'),
        '44F460':('另址行为不同','438610',
                  '前驱链长 1、2 时本体各写 2 点，细格分别写 0、1 点。不能互套上限和计数。',
                  '未见在用路径调用该版本，保留第三版长链边界。'),
        '44F870':('另址同规则','438AD0',
                  '47D335 直调。5 条历史路线均进入，准入记录另有 16/22。整段可通才写终点，128 组输出吻合。',
                  '在用的是细格版本，不能据此给粗格新增调用。'),
        '44F940':('另址同规则','438BA0',
                  '47733D 和 47EA87 调用。行为 23 两表三种转向共 6 次进入细格，取最后可达点。128 组输出吻合。',
                  '行为分派由合成输入启动，未命中粗格本体。'),
        '4A2700':('同表不同操作','4A24A0',
                  '开课 31 步中 15 步到头插。未见反向移除。组计数为零时单独调用移除可减成 −1。',
                  '没有从排课接入异常减计数的依据。'),
        '4A28D0':('同表不同操作','4A2980',
                  '教师 102 选组 1。计数强置 0，末行有效且未屏蔽时仍列入。教师移动、整理有 30、46 例经过列表整理。',
                  '实际列表扫描百行，不依赖候选反复比较第 count 行。'),
        '4E3290':('不同用途','49F6C0',
                  '新闻用月×5+周−1，课程用月×6+周。候选有 60 个比较点，没有外部写回。5 处同值位于单位模板内。',
                  '无证据将比较点当作新增周事件。')
    }
    need(set(rules)=={r[0] for r in db[27][2] if r[1]=='规则候选'},'candidate set')
    need(len(addresses(full['xrefs']['7AA9EA']))==9,'course count references')
    prior = {r[0]:r for r in db[27][2]}
    return ['七项对照','函数 原用途 规则关系 对照地址 入口及行为 判断限制 原函数隔离结果',
            [[n,prior[n][2],*rule,prior[n][5]] for n,rule in rules.items()],[2],
            '七个原地址均未证实自然调用。对照地址指另一处实现或相关操作。点击原地址看导出，点击关系查该函数在 459 项中的证据。']


def fourth_review(root,data_dir,image,commands,segments,db):
    path = root/'analysis/game-mechanisms-rea-v4.json.gz'
    need(digest(path.read_bytes()) in (root/'docs/game_mechanisms.md').read_text(encoding='utf8'),
         'REA activation digest')
    report = packed(path)
    runs = report['runs']
    need(report['image']==digest(image) and
         [(len(r['callers']),len(r['xrefs'])) for r in runs]==[(522,544),(42,513)],'activation scope')
    for dst,sites in [(0x4ce460,(0x454a34,0x455276)),(0x4ce8f0,(0x454d8b,0x4552a5)),
                      (0x438ad0,(0x47d335,)),(0x438ba0,(0x47733d,0x47ea87)),
                      (0x424f80,(0x448bcc,)),(0x49dd70,(0x5714e1,))]:
        for pc in sites:
            need(image[pc-0x400000]==0xe8 and (pc+5+read32(image,pc+1))&0xffffffff==dst,pc)
    for n,expected in {'438BA0':[0x4771d0,0x47e680],'438AD0':[0x47d210],
                       '4A24A0':[0x4a2ba0]}.items():
        need(addresses(runs[1]['callers'][n])==expected,'reference callers '+n)
    history_checks(root,image)
    rows = [r for r in db[0][2] if r[0] in ('E12','E13','E16')]
    need(len(rows)==3 and all(r[4]=='常规未开' for r in rows),'fourth review')
    db[10][4] = '第一版提出的 23 项，判定已同步至第四版。'
    db[26][4] = '第二版留下的六项。后三项详见「异常路径」及「场景回读」。未覆盖外部输入、其他版本与任意改档。'
    db[27][4] = '第三版快照，未见外部引用的 459 项已复核，5713C0 的用途见「459追查」。'+db[27][4]
    db.append(['三项复核',db[0][1],rows,[4,1,3],
               '这三项共用 40 段。所查原版常规来源均未接通。可切换「场景回读」检查包来源，再看「异常路径」的两条分支。'])
    db.append(seven_rules(db,runs[0]))
    db.extend(graph(root,image,db,runs))
    db.extend([scenario_table(image,db,runs[0]),abnormal_paths(data_dir,commands,segments,db,runs[0])])
    db.append(loaders(image,packed(root/'analysis/game-mechanisms-rea-v2.json.gz')['entries'],runs[0]))
    return db

def loaders(image,entries,full):
    def calls_to(dst):
        return {(n,p) for n,row in entries.items() for p,t in row[4] if t==dst}
    need(calls_to('4DA8A0')=={('4DA860','4DA87E'),('4536C0','453853')} and
         calls_to('4DA8E0')=={('4DA8A0','4DA8BC')},'scenario chain')
    need(calls_to('460040')=={('49E2B0','49E315')} and not calls_to('461690') and
         not calls_to('462E70') and read32(image,0x59b0e4)==0x460300 and
         read32(image,0x4519a3+6*4)==0x45182d,'trial title')
    need({n for n,_ in calls_to('4E3170')}=={'4E1CA0','4D12D0'} and
         {n for n,_ in calls_to('4E31C0')}=={'4E1CA0','4D1360'},'flag writers')
    sites = {'460471':(0x460460,80),'461AC8':(0x461ab7,78),'461AFB':(0x461aea,79),
             '461B53':(0x461b42,9),'4632A8':(0x463297,78),'4632DB':(0x4632ca,79),
             '46330E':(0x4632fd,76),'463341':(0x463330,77),'46338C':(0x46337b,80)}
    rows = []
    notes = {'460410':'体验版任务 2，未见常规首发。选择 1 装载 80。',
             '461A70':'未见 461690 的直接调用。',
             '463250':'未见 462E70 的直接调用。选择 4 可装载 80。'}
    calls = calls_to('4DA860')
    need(len(calls)==11 and {n for n,_ in calls}=={f'{n:X}' for n in addresses(full['callers']['4DA860'])},
         'load sites')
    for n,p in sorted(calls):
        if n=='448A30':
            rows.append([n,p,'联机','槽选取','槽 73 默认关闭。强制取号 199，回读 96，随后进入编号不符分支。'])
        elif n=='4B8FF0':
            rows.append([n,p,'学校','7A5308','由 4A6A10 填入。100 个模板中 34 个有首场景字段。'])
        else:
            at,value = sites[p]
            need(image[at-0x400000:at-0x400000+9]==struct.pack('<BHIH',0x66,0x05c7,0x7f4488,value),
                 'trial immediate')
            note = notes[n]
            if p=='461B53':
                need(read16(image,0x461b40)==80 and at==0x461b42,'trial overwrite')
                note += '461B39 先写 80，461B42 覆写 9，实际传 9。'
            rows.append([n,p,'体验版',str(value),note])
    return ['装载调用','函数 调用点 来源 入参 条件与限制',rows,[2,0],
            '4DA860 的 11 个直接调用点。另有 453853 经 4DA8A0 续关，以及回放模式的整块恢复。']
