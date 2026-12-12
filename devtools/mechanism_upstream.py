"""Third inventory. Separate evidence for a function body, an incoming edge and player reachability."""
from collections import Counter, defaultdict
from hashlib import sha256
from struct import unpack_from
import gzip
import json
import re

if __package__:
    from .mechanism_review import file_refs, need, u32
else:
    from mechanism_review import file_refs, need, u32


def word(image, va):
    return unpack_from('<H', image, va-0x400000)[0]


def relative(image, lo, hi):
    for m in re.finditer(rb'[\xe8\xe9]',image[lo-0x400000:hi-0x400000]):
        pc = lo+m.start()
        yield pc,pc+5+unpack_from('<i',image,pc-0x400000+1)[0]


# Each special case has a concrete operation and a link to the export. Calling a
# function synthetically proves its effect only. It does not add a player entry.
PRIORITY = {
    '436850': ('规则候选','H · 80 的条件','436874–99 仅场景80要求 4E2760(80,3,1)。8093C0 的 bit30，经 4E29E0 写回可改变返回值。未找到消费此判断的入口。'),
    '437280': ('游戏辅助','H13 · 重复目标','与 4373A0 同序。4313F0 后两项计数都为0写结果1，否则 431890 成立或时间耗尽写5。未另计关卡。'),
    '44E7A0': ('游戏辅助','F · 取坐标','经 44E740 取点，将两个字节扩为两个16位坐标。'),
    '44F460': ('规则候选','F · 路径点串','前驱链长1或2时写首点及终点，更长时反向列出链再附终点。100个节点可输出101点，101个节点仅写100点。'),
    '44F870': ('规则候选','F · 整段直达','44F680 逐格通过才清目标并写一个终点，途中过不去则失败。'),
    '44F940': ('规则候选','F · 沿方向截取','606910 方向步进到边界或 44F680 失败，至少一步成功才写最后一个可达点。'),
    '44FAA0': ('游戏诊断','F · 绘制格点','44E650 取点，按 32×16 与镜头偏移绘制矩形。'),
    '459450': ('游戏诊断','I · 手选战果','SPACE 继续，ENTER 用选择值写战果并清目标和单位记录。没有玩家可用的结算入口证据。'),
    '474170': ('游戏诊断','F · 单位打印','按字段输出单位诊断信息。'),
    '474560': ('游戏诊断','F · 单位打印','按字段输出单位诊断信息。'),
    '48F150': ('游戏辅助','G · 效果','转 46BE50，固定 414h、0、-48。'),
    '48F1A0': ('游戏辅助','G · 效果','转 48CEB0，未见新增效果判断。'),
    '4936E0': ('游戏诊断','F · 脚本计时','455680 输出 ScriptTimer，参数10。'),
    '493720': ('游戏诊断','F · 间隔显示','455A70 输出 Interval，参数10。'),
    '493760': ('游戏诊断','F · AP计时','456130 输出 ApTimer，参数10。'),
    '4963D0': ('游戏辅助','A15 · 模式判断','只读 +117C3C 非零。1、2、255 均返回真，不负责开启回放。'),
    '4A2700': ('规则候选','B · 课程记录移除','取第 count 行的 ID 与组号比较，未命中仍减计数。命中后 +2 取前行，+8 不移。空表变 -1。未接到常规排课。'),
    '4A28D0': ('规则候选','B · 同表查找','4A2927–3C 反复比较第 count 行的 ID 和组号，未用循环索引定位。RET 8，仅见首参数参与，无外部写回。'),
    '4A2D60': ('游戏辅助','B · 课程分组','4A2980(0) 取组0有效且未处理记录，按 74BED6 分组。'),
    '4C4D80': ('游戏辅助','E · 读表','624520 + 0x26 × 编号的首个字，返回值高位保留地址部分。'),
    '4CDF80': ('游戏辅助','E · VM字段','清一组 E0 步长记录的多个字段及 +92E0，4CE8F0 尾部读取。'),
    '4CE730': ('游戏辅助','E10 · 保留请求','4CE4B0 的返回任务参数固定 7F，4CE560 保留 +92DC。'),
    '4CE870': ('游戏辅助','E · VM循环','4D0860 初始化，4CE8F0 与 422360 循环，再调 4D0750。'),
    '4D7A10': ('游戏辅助','A · 存读界面','循环调用 4D9880 和 422360，未见独立存档格式。'),
    '4DB420': ('游戏辅助','C · 单项数值','清 0x28 字节，4DD510 模式1复制单项结果，模式0才走累加上限。'),
    '4DB470': ('游戏辅助','G · 单项数值','清 0x24 字节，4DCF00 模式1按 738998 回调后复制结果，与模式0累加分开。'),
    '4E21B0': ('游戏辅助','H · 场景字段读','4E21F0 首参 -1 取当前场景，按 7F8020+场景×B0 访问。'),
    '4E2440': ('游戏辅助','H · 场景字段写','4E2480 首参 -1 取当前场景。同 4E21B0 的分场景表，区别于 809348 共享区。'),
    '4E3290': ('规则候选','B · 周历比较','C 导出省略了月×5+周及60组比较。机器码未见对应业务写回，不能据此增加事件。'),
}

# Upper bounds partition the fixed v2 cohort. A neighbourhood is intentionally
# weak evidence. Expose per-entry symbols, data references and callees as well.
FAMILIES = [
    ('402DE0','图元与顶点'),('410A30','图形设备、状态与绘制'),('411D00','异步键状态'),
    ('415E60','计时、窗口与显示'),('416640','字符串复制'),('41F670','设备、资源与对象管理'),
    ('424F30','窗口、区域与消息'),('424FC0','文件输出'),('4271E0','键盘与输入法'),
    ('428F80','配置与内存'),('42A9C0','路径、文件与对话框'),('42B2F0','标量与对象字段'),
    ('42BC20','系统外壳、图标与拖放'),('42C400','系统与多媒体接口'),
    ('437650','色值打包'),('441A50','列表、对象与通信封装'),('44D0D0','诊断输出'),
    ('44FAA0','坐标与相邻位置'),('450C70','磁盘与路径'),('45E5D0','绘制、字体与声音测试'),
    ('49DD30','文字输入'),('4B88C0','面板与图块绘制'),('4CD760','脚本与文本辅助'),
    ('4DB1E0','媒体设备封装'),('4E30F0','转调 49E8B0'),('505930','图形相关辅助'),('5060E0','对象与配置辅助'),
    ('527214','通用参数转发'),('527709','浮点向量'),('52AF68','资源、字符与格式转换'),
    ('53AE27','色值、向量与矩阵'),('53D30E','数据与数学辅助'),('546892','数据处理、浮点与转换'),
    ('55EB50','块数据、位流与编解码'),('56DF70','浮点、异常及底层包装'),('570A50','分配、堆与诊断'),
    ('5711D0','浮点与计算封装'),('5713C0','异常筛选'),('571B40','字符分类与掩码'),
    ('572860','数学与数值转换'),('575610','报告与异常辅助'),('578A80','浮点、分配与堆'),
    ('57EE90','数值、错误与输入输出'),('5858E0','转换与底层支持'),('587790','文件与字符串'),
    ('5881D0','多字节字符'),('58DCF0','文件、内存与通用辅助'),
]


SUPPORT = {
    '81609F':'转入 8160A9','832CF0':'转入 832CFA','836DD0':'转入 836DDA',
    '833F61':'保存参数至 874868','833F70':'有限字节比较','834C73':'按偏移遍历短整数',
    '834DF7':'系统库接口','83593C':'环境变量与消息框','836BF5':'文件读入',
    '836D3F':'模块文件查询','836DE9':'内存属性查询','836F19':'分配辅助',
    '8371FD':'一组全局对象释放','837283':'窗口、定时器与消息处理',
    '83BED7':'内存操作','83C4AE':'内存操作','843ED4':'字节查表与计数',
    '8493DD':'运行库候选 · 异常展开','8495E3':'运行库候选 · 启动参数',
    '84D624':'运行库候选 · 错误退出','84DA4C':'多级转调','85E000':'段首转调','85EB04':'附加段内部引用',
}


def identify(name, src, row, slots):
    if name in PRIORITY:
        return (*PRIORITY[name], '隔离验证' if name in
                ('436850','44F460','44F870','44F940','4A2700','4A28D0','4E3290','4963D0','4CE730') else '指令或正文')
    if name in SUPPORT:
        return '附加段待定',SUPPORT[name],'可定位局部操作，未核实模块来源或游戏任务。','指令或正文'
    if name=='411516':
        return '边界冲突','411290 内部','41150F 的栈初始化包含 E8 同值，411516 是函数内部跳转。','指令或正文'
    if 'Library Function' in src[:300]:
        signature = src.split('Library Function',1)[1].splitlines()[1].strip()
        symbol = '_set_new_handler' if '_set_new_handler' in signature else signature.split('(')[0].split()[-1]
        need(symbol and 'Library' in signature+src[:300],name)
        return '库签名',symbol,'导出带库签名。多重匹配或模板同形时只列首个候选。','签名线索'
    if name=='4CD570':
        return '空壳或常量','固定返回真','XOR EAX,EAX 后的 JNZ 不成立，返回 AL=1。','指令或正文'
    if name in slots:
        group, desc = slots[name]
        if group=='256项':
            need('00874450' in src, name)
        return '附加段表函数',group,desc,'表与分派'
    if name>='80E000':
        if '814940'<=name<='814AEE':
            return '附加段辅助','整数与位运算','短算术或位处理，与同段表区相邻。','同族推断'
        if name<='8119E1' or '83D7E9'<=name<='84152A':
            return '附加段辅助','内存与数据处理','缓冲区、复制或数据处理族，未确认调用场景。','同族推断'
        return '附加段待定','用途待查','仅能定位结构或引用，未接到游戏任务。','未定'
    if name<'520000' and row[0]<=26 and not row[1] and not row[4]:
        tail = re.search(r'\n  return( [01])?;\s*\}\s*$',src)
        if tail and src[:tail.start()].rstrip().endswith('}') and src.count('{')==2:
            return '空壳或常量','无业务写回','仅栈初始化，返回'+(tail[1] or '空')+'。','指令或正文'
    family = next(desc for end,desc in FAMILIES if name<=end)
    if name<'520000':
        return '引擎与通用辅助',family,'按接口、同组用途和直接调用归档。','同族推断'
    if name<'56CFB0':
        return '通用库候选',family,'图形或数据工具族，具体库归属未定。','同族推断'
    return '运行库候选',family,'按相邻签名、指令与调用族归档，未认定具体库函数名。','同族推断'


def slot_groups(image):
    groups = {}
    # Check the indexed call operand as well as the table contents.
    for base,size,stride,site,prefix,label in (
        (0x86e81c,256,4,0x83ae0c,'ff148d','256项'),
        (0x872c00,20,4,0x8230cd,'ff1495','配对表A'),
        (0x872c50,20,4,0x8230f3,'ff1485','配对表B'),
        (0x872db0,20,4,0x83ac67,'ff1485','复用表'),
        (0x872e80,10,12,0x83ec96,'ff91','记录表')):
        insn = bytes.fromhex(prefix)+base.to_bytes(4,'little')
        need(image.startswith(insn,site-0x400000),('dispatch',hex(site)))
        for i in range(size):
            name = f'{u32(image,base+i*stride-0x400000):X}'
            desc = f'{site:X} 间接调用，{base:X} 第{i}槽'
            if name in groups:
                groups[name][1] += '，'+desc
            else:
                groups[name] = [label,desc]
    return groups



def boundaries(image, sites, exports):
    """Recover plausible basic blocks from code anchors independently of E8 matches."""
    from bisect import bisect_right
    from capstone import Cs, CS_ARCH_X86, CS_MODE_32
    cs = Cs(CS_ARCH_X86,CS_MODE_32)
    anchors = {int(k,16):'导出' for k in exports}
    for m in re.finditer(rb'\xcc{2,}(?=[^\xcc])|\x55\x8b\xec|\x8b\xff\x55\x8b\xec',image):
        pad = m[0][0]==204
        anchors.setdefault(0x400000+(m.end() if pad else m.start()),'填充后' if pad else '序言')
    for a,target in relative(image,0x401000,0x592000):
        if 0x520000<=target<0x592000 and image[a-0x400000]==0xe8:
            anchors.setdefault(target,'另一个E8目标')
    for m in re.finditer(rb'\xc3|\xc2[\x04\x08\x0c\x10\x14\x18\x1c\x20]\x00',image[0x120000:0x192000]):
        anchors.setdefault(0x520000+m.end(),'疑似RET后')
    starts = sorted(anchors)
    decoded, pending = {}, set(sites)
    seeds = {a for target in sites for a in starts[max(0,bisect_right(starts,target)-24):bisect_right(starts,target)]
             if 0<=target-a<8192}
    for start in sorted(seeds,key=lambda v:(anchors[v]=='疑似RET后',-v)):
        if not any(start<=s<start+8192 for s in pending):
            continue
        queue, seen = [start],set()
        while queue:
            a = queue.pop()
            if not start<=a<start+8192 or a in seen:
                continue
            for pc,size,op,arg in cs.disasm_lite(image[a-0x400000:start+8192-0x400000],a):
                if pc in seen:
                    break
                seen.add(pc)
                if pc in pending and size==5 and op in ('call','jmp') and arg.startswith('0x'):
                    decoded[pc] = f'{anchors[start]} {start:X} 可解码至 {op.upper()}'
                    pending.remove(pc)
                if op.startswith('j') and arg.startswith('0x'):
                    queue.append(int(arg,16))
                if op.startswith('ret') or op in ('jmp','int3','ud2','hlt'):
                    break
    return decoded


def graph(root,image,db,report):
    names = [r[0] for r in db[20][2] if r[1]=='待找上游']
    cohort = sha256(' '.join(names).encode()).hexdigest()
    need(cohort==report['cohort']=='cf0e45a47e5112425dfe18fb34c71c2ff5793a4dcadb363d2a114e0f7f718b59',
         'v2 residual membership or order changed')
    old = json.loads(gzip.decompress((root/'analysis/game-mechanisms-rea-v2.json.gz').read_bytes()))['entries']
    todo = set(names)
    slots = slot_groups(image)
    need(len(slots)==299 and slots.keys()<=todo and PRIORITY.keys()<=todo,'review sets')
    incoming = defaultdict(list)

    def add(target,origin,kind,reason):
        incoming[target].append([target,f'{origin:X}',kind,reason])

    for name in names:
        lines,digest,callers,refs = report['entries'][name]
        need(lines==old[name][0] and len(digest)==64,name)
        for pc in sorted({int(x.split(':')[-1],16) for x in refs}):
            if name in ('5870E0','848C50'):
                add(name,pc,'内部回跳','同函数内部')
            elif name in ('80E000','85E000'):
                need(u32(image,pc-0x400000)==int(name,16)-0x400000,name)
                add(name,pc,'区段RVA','指向段首，未见调用')
            elif pc<0x86e000:
                need(image[pc-0x400000:pc-0x400000+2]==b'\xff\x15' and
                     u32(image,u32(image,pc-0x400000+2)-0x400000)==int(name,16), name)
                add(name,pc,'间接调用','REA 来调 '+' '.join(callers))
            else:
                need(u32(image,pc-0x400000)==int(name,16),(name,pc))

    # Unaligned fields and aliases are deliberate. A data value alone cannot prove a call.
    for match in re.finditer(rb'(?=(..[\x40-\x86]\x00))',image,re.S):
        name = f'{int.from_bytes(match[1],"little"):X}'
        if name not in todo:
            continue
        j = match.start()
        if name in slots:
            tag,note = '分派表',slots[name][1]
        elif name in ('8490E6','84D624'):
            tag,note = '槽地址','另有 FF15 交叉核对'
        elif name in ('81609F','832CF0','836DD0'):
            tag,note = '连续指针','86E28C 起三项，调用方未定'
        elif image[j-3:j]==b'\xc7\x46\x04':
            tag,note = '回调写入','C7 写入对象 +4，未确认调用'
        elif name=='837283':
            need(image[j-1]==0x68,name)
            tag,note = '压栈值','PUSH 同值，未确认调用'
        else:
            need(name in ('450020','411D00','80E000'),name)
            tag,note = '数据同值','宽字符文本' if name=='450020' else '非对齐记录，未证实指针'
        add(name,j+0x400000,tag,note)

    for lo,hi in ((0x401000,0x592000),(0x80e000,0x86e000)):
        for pc,dest in relative(image,lo,hi):
            name = f'{dest:X}'
            if name not in todo:
                continue
            i = pc-0x400000
            if image[i-2:i]==b'\xc7\x45':
                tag,note = '误报','位于 C7 45 的位移字段，不能按 E8 解读'
            elif name in ('4265F0','459FB0'):
                site,skip = (0x4273bf,0x427514) if name=='4265F0' else (0x459e1d,0x459f98)
                need(next(relative(image,site,site+1))==(site,skip) and site<pc<skip,name)
                tag,note = '前路跳过',f'{site:X} 直接跳 {skip:X}，未从此路径执行'
            elif name in ('56D0D0','57CA00'):
                need(image[i]==0xe9 and image[i-5] in (0xb8,0xba),pc)
                tag,note = '运行库跳转','立即数装载后 E9 到库入口'
            else:
                tag,note = '相对转移候选','按 E8/E9 反算，缺完整调用方边界'
            add(name,pc,tag,note)

    sites = {int(e[1],16) for paths in incoming.values() for e in paths if e[2]=='相对转移候选'}
    decoded = boundaries(image,sites,old)
    for paths in incoming.values():
        for e in paths:
            if e[2]=='相对转移候选' and int(e[1],16) in decoded:
                e[2],e[3] = '局部解码',decoded[int(e[1],16)]+'，起点仍需上游证据'
    bodies,edges = [],[]
    priority = '间接调用 分派表 运行库跳转 回调写入 连续指针 压栈值 局部解码 相对转移候选 前路跳过 误报 数据同值 区段RVA 内部回跳'.split()
    for name in names:
        src = (root/'analysis/decomp_all'/f'{name.lower()}.c').read_bytes().decode('latin1').replace('\r','')
        lines,cond,ind,jumps,calls = old[name]
        kind,family,note,grade = identify(name,src,old[name],slots)
        targets = ' '.join(dict.fromkeys(t for _,t in calls if t!='56CE80'))
        api = re.findall(r'\b([a-zA-Z_]\w{2,})\s*\(',src.split('{',1)[-1])
        signals = [s for s in api if not s.startswith('FUN_') and s not in ('for','while','switch','return','sizeof')]
        signals += re.findall(r'\bAPI_\w+_DLL_(\w+)',src)
        signals += re.findall(r'(?:DAT_|PTR_\w*?_)00([0-9a-f]{6})\b',src)
        if not signals:
            offsets = re.findall(r'param_1 \+ (0x[0-9a-f]+|\d+)\b',src)
            signals.extend('对象+'+n for n in offsets[:5])
            if 'float' in src:
                signals.append('浮点')
            if 'return param_3;' in src:
                signals.append('返回参数3')
            if 'return param_1 < 0x80;' in src:
                signals.append('小于128')
            if 'return param_1 & 0x7f;' in src:
                signals.append('低7位')
        _,_,callers,refs = report['entries'][name]
        paths = sorted(incoming[name],key=lambda e:int(e[1],16))
        edges.extend(paths)
        tags = {e[2] for e in paths}
        status = next((p for p in priority if p in tags),'未见外部引用')
        bodies.append([name,kind,family,grade,status,note,' '.join(dict.fromkeys(signals))[:155],
                       targets,lines,cond,ind,len(jumps),' '.join(callers),
                       ' '.join(sorted({x.split(':')[-1] for x in refs})),len(paths)])
    need(sum(bool(r[12]) for r in bodies)==2 and sum(bool(r[13]) for r in bodies)==304,'REA queries')
    need(len(bodies)==840 and len(edges)==652 and len(PRIORITY)==29,'cohort checks')
    need(Counter(r[1] for r in bodies)=={
        '规则候选':7,'游戏辅助':15,'游戏诊断':7,'库签名':29,'运行库候选':91,'通用库候选':114,
        '引擎与通用辅助':183,'附加段表函数':299,'附加段辅助':45,'附加段待定':23,
        '空壳或常量':26,'边界冲突':1}, 'function roles')
    need(all(r[4]=='未见外部引用' and r[3]=='隔离验证' for r in bodies if r[1]=='规则候选'),
         'recheck unlinked game candidates')
    need(Counter(r[4] for r in bodies)=={
        '未见外部引用':459,'分派表':299,'局部解码':51,'相对转移候选':9,'回调写入':5,
        '连续指针':3,'压栈值':1,'运行库跳转':2,'间接调用':2,'前路跳过':2,'内部回跳':2,
        '数据同值':3,'区段RVA':1,'误报':1}, 'reconcile upstream grades')
    print('cohort',Counter(r[1] for r in bodies),Counter(r[4] for r in bodies))
    print('sources',len(edges),Counter(e[2] for e in edges))
    bodies.sort(key=lambda r:(r[0] not in PRIORITY,r[1]!='规则候选',r[0]))
    return [
        ['840函数','函数 分类 用途 依据 上游 解释 接口或全局引用 直接下游 指令 条件 间接调用 内存跳转 REA调用方 REA引用点 来源数',bodies,[1,4,3],
         '固定二版名单，每个入口一行。用途依据和上游证据分列。直接下游省略编译器栈检查 56CE80。全局引用或接口截至155字符。点击来源数查看全部地址。'],
        ['引用明细','目标 来源地址 类型 边界',edges,[2],
         '按目标和地址去重 REA 别名。分派表列槽地址，解释列给出取表指令。字节同值、前路跳过和函数内部回跳均不算外部调用。'],
    ]


def requests(image,db,report):
    sites = defaultdict(list)
    for pc,target in relative(image,0x401000,0x592000):
        if image[pc-0x400000]==232 and target in (0x439e30,0x4ce210):
            sites[target].append(pc)
    loads = defaultdict(list)
    for pc in sites[0x4ce210]:
        j = pc-0x400000
        if pc==0x49e4a5:
            need(image[j-14:j-12]==b'\x6a\xff','dynamic loader')
            name,request = '动态路径',-1
        else:
            need(image[j-12]==106 and image[j-10]==104,'loader args')
            request = unpack_from('b',image,j-11)[0]
            addr = u32(image,j-9)-0x400000
            name = image[addr:addr+96].split(b'\0')[0].decode().split('\\')[-1][:-4].upper()
        loads[name].append((pc,request))
    need({k:[n for _,n in v] for k,v in loads.items()}==
         {'CH001':[8],'CH002':[9],'CH003':[7,18],'MVP':[-1],'MM001':[-1],
          'MENU001':[22],'动态路径':[-1]},loads)
    rows = []
    for pc in sites[0x439e30]:
        j = pc-0x400000
        need(image[j-9:j]==bytes.fromhex('8b 0d 00 4a 7a 00 83 c1 10'),pc)
        if pc==0x4d1b0b:
            need(image[j-10]==0x50,'variable')
            kind,value,note = '返回字段','+92DC','4D1A80 读 7E0F04，-1 跳过。可见加载参数见本表。'
        else:
            need(image[j-11]==106,pc)
            value = unpack_from('b',image,j-10)[0]
            kind,note = '直接请求','439E30'
            need(value not in (22,24),'new producer')
        rows.append([f'{pc:X}',kind,value,note,'是' if hex(pc) in report['entries']['439E30'][3] else ''])
    need(len(rows)==65 and sum(r[1]=='返回字段' for r in rows)==1,'task sites')
    for name,items in loads.items():
        for pc,value in items:
            rows.append([f'{pc:X}','加载返回值',value,name+' → 4CE210',
                         '是' if hex(pc) in report['entries']['4CE210'][3] else ''])
    return ['任务请求','调用点 类型 请求或返回值 去向 本轮REA引用',rows,[1],
            '扫描主代码 E8，逐一核对调用前的传参。65 处请求与 8 处加载分开。REA 引用为空时仍保留原字节核对到的调用。']


def script_routes(data_dir,commands,db):
    pools = {r[0] for r in db[12][2] if r[2]=='资料池'}
    links = defaultdict(list)
    names = {r[0] for r in db[12][2]}
    for p in data_dir.rglob('*.YBC'):
        if p.parent.name=='BIG5' or p.parent.name=='YSTEXT':
            continue
        data = p.read_bytes()
        refs = file_refs(data)
        for off,op,size in commands(data,0,len(data)):
            if op in (15,172):
                dest = refs[unpack_from('<H',data,off+4)[0]][:-4]
                if dest in names:
                    links[p.stem].append((off,dest))
    rows,seen = [],set()
    for kind,roots in (('四根','CH001 CH002 CH003 MVP'),('追加MM','MM001'),('追加菜单','MENU001')):
        queue = [(k,k) for k in roots.split()]
        for name,path in queue:
            if name in seen:
                continue
            seen.add(name)
            rows.append([name,kind,path])
            queue.extend((d,path+f'+{pc:X} → {d}') for pc,d in links[name] if d not in seen)
    rows.extend([k,'资料池' if k in pools else '入口未明',''] for k in sorted(names-seen))
    need(Counter(r[1] for r in rows)=={'四根':150,'追加MM':26,'追加菜单':30,'入口未明':3,'资料池':8},'routes')
    need(Counter(r[1] for r in rows if r[0].startswith('CHAPTER'))=={'四根':132,'追加菜单':21} and
         {r[0] for r in rows if r[1]=='入口未明'}=={'FUNCTIONEXP','MAP','HATUBAI'},'script groups')
    need((0x264,'MM001') in links['MENU006'] and (0x148,'KOJINMAIN') in links['MM001'],'personal')
    return ['脚本分层','文件 最早来源 仅按15与172追溯的路径',rows,[1],
            '从 CH001、CH002、CH003、MVP 开始，再依次添加 MM001 和 MENU001。每层排除上层已覆盖文件。仅按文件关系可达，忽略条件和日期，不能推定常规可玩。']


def network(image,db):
    rows = []
    for slot,mode,scene,label,*_ in db[16][2]:
        enabled = word(image,0x6000b0+2*slot)
        loaded = word(image,0x6ad1d0+42*scene)
        rows.append([slot,mode,scene,label,enabled,loaded,'一致' if scene==loaded else '回读不同'])
    need([r[0] for r in rows if r[4]]==[*range(11),*range(64,73)], 'network enable')
    need([r for r in rows if r[2]!=r[5]]==[[73,1,199,69,0,96,'回读不同']], 'scene reload')
    adr = u32(image,0x6001b0+324*69-0x400000)-0x400000
    need(image[adr:adr+64].split(b'\0')[0].decode('cp932')=='デバックシナリオ199','label 69')
    return ['场景门槛','槽 模式 场景 名称号 初始开关 回读号 核对',rows,[6,4,1],
            '6000B0 两组各64个短整数。初始非零是选择条件之一。4DA8E0 重新从记录首字装入场景号。未测试真实联机。']


def variants(data_dir,commands,segments,db):
    packets = {}
    for name in ('T0080','T0082','T0086','T0090'):
        data = (data_dir/f'TACTICS/SCRIPT/{name}.BIN').read_bytes()
        for g,i,start,end in segments(data):
            rows = list(commands(data,start,end))
            packets[name,g,i] = (data,start,end,rows)
    def window(key,index):
        data,_,_,ops = packets[key]
        part = ops[index:index+11]
        return [op for _,op,_ in part],[data[p+2:p+n] for p,op,n in part]
    current,ref = window(('T0080',1,3),19)
    need(current==[43,44,48,31,43,44,48,31,24,12,21],'reference window')
    out = []
    for name,g,i,*_ in db[14][2]:
        data,start,end,ops = packets[name,g,i]
        first = ops[0][0]
        short = [j for j,(_,op,n) in enumerate(ops) if op==30 and n==12]
        if len(ops)==1:
            standard,s,e,paired = packets['T0086',g,i]
            need(len(paired)==1 and paired[0][1:]==(19,4) and
                 data[first+2:end]==standard[paired[0][0]+2:e],'single record')
            if name!='T0090':
                need(data[start:first]==standard[s:paired[0][0]],'same header')
            match = f'T0086 {g}/{i} 的单条19，'+('段头少一项' if name=='T0090' else '仅编号不同')
            stop = ops[0]
        else:
            if short:
                old,payload = window((name,g,i),short[0]-3)
                need(old==[42,43,47,30,42,43,47,30,23,12,20] and payload==ref and
                     short==[short[0],short[0]+4],(name,g,i))
                match = f'+{ops[short[0]-3][0]:X} 起11条长度及参数同 T0080 1/3 第20–30条'
            else:
                need((name,g,i)==('T0090',0,1),'no short pair')
                match = '无短30，条件0跳至短129'
            off = ((0x34 if (g,i)==(0,1) else 0xd8 if (g,i)==(1,1) else 0x3c)
                   if name=='T0090' else 0x74 if (g,i)==(1,1) else 0x20)
            stop = next(r for r in ops if r[0]==first+off)
        pc,op,size = stop
        out.append([name,g,i,f'{first:X}',len(ops),f'+{pc-first:X}',op,size,
                    '清理' if op==19 else '缺参数前停',' '.join(f'{ops[j][0]:X}' for j in short),match])
    need(Counter(r[6] for r in out)=={100:4,19:5,129:13,137:9,148:9},'probe outcomes')
    for n,expected in ((80,{0:3063,1:9}),(82,{0:6144})):
        need(Counter((data_dir/f'TACTICS/MAP/MAP{n}.BIN').read_bytes()[18::6])==expected, 'event cells')
    events = []
    for (name,g,i),(data,_,_,ops) in packets.items():
        if name in ('T0080','T0082') and ops[-1][1]==19:
            for p,op,size in ops:
                if op in (113,114,115,124,125):
                    events.append((g,i,p,op,[u32(data,j)&0xfffffff for j in range(p+4,p+size,4)]))
    need(events==[(0,1,0x3f8,113,[1,1]),(1,1,0x28fc,113,[1,0]),
                  (1,2,0x2e32,125,[0,0,3,600]),(1,2,0x2e46,113,[2,0])],events)
    return ['异常对照','包 组 子段 代码起点 记录数 相对停点 指令 长度 停止原因 短30文件偏移 对照',out,[0,8,6],
            '按原段头装入，VM 工作区清零，开预检，逐步分派。停点来自独立机器码探针断言。对照不改派指令。偏移均为十六进制。']


def third_review(root,data_dir,image,commands,segments,db):
    packed = (root/'analysis/game-mechanisms-rea-v3.json.gz').read_bytes()
    need(sha256(packed).hexdigest() in (root/'docs/game_mechanisms.md').read_text(encoding='utf8'),
         'REA upstream report digest')
    report = json.loads(gzip.decompress(packed))
    need(report['image']==sha256(image).hexdigest() and len(report['entries'])==884
         and len(report['data'])==11, 'REA scope')
    history = json.loads((root/'analysis/school-tactical-startup-v1-20261009.json').read_bytes())
    need(history['source_image_sha256']==report['image'],'startup image')
    histories = []
    for case in history['cases']:
        for phase in case['phases']:
            if phase['phase']!='startup_prefix':
                continue
            coverage = phase['coverage']
            need({'0x496390','0x496490'}<=set(coverage['visited_function_entries']) and
                 ['0xe117dcc','0xe117dcd'] in coverage['native_written_ranges'] and
                 case['task_after']['unitctrl_mode']==0,'mode history')
            histories.append(case['name'])
    need(histories==['initial','student9_waiting','fifth_class'] and
         set(report['entries']['496390'][3])=={'0x4516e0','0x465a6a'}, 'A15 startup')
    need(unpack_from('<4H',image,0x225540)==(278,10,75,19) and
         unpack_from('<4H',image,0x2254c0)==(9,719,197,42) and
         unpack_from('<7I',image,0xa7c16)==(0x4a72cc,0x4a72da,0x4a72e8,0x4a72f6,0x4a72ca,0x4a72ca,0x4a7304),
         'personal menu')
    a,b = [(root/f'analysis/decomp_all/{k}.c').read_bytes().decode('latin1').replace('\r','').splitlines()[14:34]
           for k in ('437280','4373a0')]
    need(a==b and len(a)==20 and '4313f0' in a[2],'duplicate objective')
    need({r[0] for r in db[3][2] if r[7]=='T0090' and r[3]=='默认断言' and not r[4] and not r[5]}==
         {81,90,91,92,93,94,96,97},'T0090 scene sources')
    rows = {r[0]:r for r in db[0][2]}
    ids = 'A15 C08 E10 E12 E13 E16'.split()
    db[20][1] = db[20][1].replace('归类','二版归类')
    db[20][4] = '二版基线，待找上游的840个地址已在「840函数」重新核查。'+db[20][4]
    db[10][4] = '第一版提出的23项，判定已同步至第三版。'
    db.append(['六项复核',db[0][1],[rows[k] for k in ids],[4,1,3],
               '前三项已有常规路径判断。后三项同属异常脚本，停点已查明，原始意图和自然入口保留待核。详见异常对照、场景门槛、脚本分层及任务请求。'])
    db.extend(graph(root,image,db,report))
    db.extend([variants(data_dir,commands,segments,db),network(image,db),script_routes(data_dir,commands,db),
               requests(image,db,report)])
    return db
