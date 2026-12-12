"""Static predictions for the event delivery and resource gates, checked by x86 probes."""
from struct import unpack_from
from itertools import product


def half(image,addr):
    return unpack_from('<h',image,addr-0x400000)[0]


def gates():
    # actions, job, skill, event type
    return product((1,12,13,14),(1,12,13,14),(453,454,455,456),(1,99,100,101,483),(0,4))


def decide(a,b,job,skill,hit):
    if a in (12,13) or b in (12,13):
        return '丢弃'
    if (job==454 and skill<100) or (job==455 and skill>=100):
        return '拦截' if hit==4 else '零值'
    return '常规'


def skill_row(image,no):
    row = 0x2c2dc8 + no*72
    return (image[row+5],half(image,0x611544+16*no),image[0x2d4e58+7*no+6],image[row+26])


def deliveries(image,no,hit,amount):
    mode,fx,kind,status = skill_row(image,no)
    out = []
    if no<=100 and fx:
        if hit!=4:
            if kind in (1,3,4,6):
                out.append((0,amount))
            if kind in (2,3,5,6):
                out.append((1,amount))
    elif amount>0 or hit!=4:
        out.append((0,amount))
    if no<=100:
        if hit!=4 and status:
            out.append((3,status))
        if no in (12,29,47):
            out.append((4,0 if no==29 else 2))
    return out


def limit(hp,change,threshold,cap):
    total = min(32767,hp+change)
    if threshold and total<1 and change<0 and threshold<=hp and threshold<=-change:
        total = 1
    return max(0,min(total,cap))


def threshold_cases():
    return product((0,1,2,39,40,41,100,135,180),
                   (-32768,-200,-135,-100,-41,-40,-39,-2,-1,0,1,40,32767),
                   (0,1,2,40,100,135,255))


def combos():
    return product((0,1,40),(1,39,40,100,160),(-99,-40,-1,10,70),(-110,-40,-1,10,70))



def damage_tables(image):
    if __package__:
        from .mechanism_gap7 import _catalog, _need
    else:
        from mechanism_gap7 import _catalog, _need
    jobs = [['、'.join(map(str,sc)),f'{u.address:X}',u.slot,u.role,u.job,u.state,u.side,u.group]
            for sc,units in _catalog(image) for u in units if u.job in (454,455)]
    _need(len(jobs)==10 and {r[0] for r in jobs}=={'80、180、280、380'},'restricted jobs')
    gate = [[*args,decide(*args)] for args in gates()]
    def describe(no,hit,value):
        names = ['HP','MP','','状态','清槽']
        return '、'.join(names[k]+str(v+1 if k==4 else v)
                        for k,v in deliveries(image,no,hit,value)) or '无'
    kinds = []
    for no in range(1,102):
        _,fx,kind,status = skill_row(image,no)
        kinds.append([no,fx if no<=100 else '',kind if no<=100 and fx else '回退',
                      status if no<=100 else '',*[describe(no,a,b) for a,b in product((1,4),(-27,0,19))]])
    thresholds = [[h,d,t,limit(h,d,t,180)] for h,d,t in threshold_cases()]
    queue = []
    for t,h,a,b in combos():
        first = limit(h,b,t,180)
        last = limit(first,a,t,180)
        alt = limit(limit(h,a,t,180),b,t,180)
        queue.append([t,h,a,b,first,last,alt,'不同' if last!=alt else '一致'])
    _need(sum(r[-1]=='不同' for r in queue)==100,'queue')
    return [
        ['受击筛选','来源行为 目标行为 目标职业 技能 事件位 结果',gate,[5,2,3,4],
         '4919F0 双方已使用且状态1。丢弃时不改目标记录+A6。否则先写来源槽，再按职业和技能分流。零值只挂HP零事件，拦截无事件，常规止于491EF0入口。'],
        ['受限职业','场景号 地址 工作槽 角色 职业 初态 阵营 组',jobs,[4],
         '穷举原版模板。初态0，还需要出场。场景索引不直接等于地图或脚本包号。'],
        ['效果投递','技能 特效字段 类型 状态 负值1 零值1 正值1 负值4 零值4 正值4',kinds,[2],
         '491EF0。列后缀为事件+6。金额−27、0、19。记录HP/MP入队、状态与清除调用，未执行附带演出。清槽表示尝试，12、47清第三槽，29另查概率。101仅作越界回退对照。'],
        ['致死判定','当前HP 变化 阈值 结果HP',thresholds,[2,0],
         '472550。上限180。阈值非零、当前HP与负变化绝对值均达到阈值、合计小于1时留1。技能5在八槽中任一槽可设阈值，0和255含人工边界。'],
        ['队列次序','阈值 当前HP 先入 后入 处理后入后 最终HP 假设先入先出 结果对比',queue,[7,0,1],
         '493090向+510头插，493450逐笔处理并清队。上限180。原程序仅运行后入先出，先入先出是公式计算的对照。所有表均为受控原指令测试输入和预期，不计入原版自然覆盖。'],
    ]
