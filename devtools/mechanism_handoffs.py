"""Read-only review of historical, isolated x86 task handoffs.

Normal page builds need only the tracked reports and small extract. To reproduce
the extract from the original local archives, run this file with --check-source.
No historical driver, native helper or emulator is imported.
"""
import gzip
from hashlib import sha256
import json
from pathlib import Path
import struct

IMAGE = '588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005'
EXTRACT = 'analysis/game-mechanisms-handoff-v6.json.gz'
NAMES = ('neutral_running', 'timeout_before_combat')
STAGES = ('script-exit-acceptance-v1-20261030', 'task-completion-acceptance-v1-20261030',
          'battle-stage-handoff-acceptance-v1-20261101', 'battle-exit-prefix-acceptance-v1-20261102',
          'unit-frontends-acceptance-v1-20261106')


def _need(condition, field):
    if not condition:
        raise ValueError(f'Isolated handoff evidence changed at {field}')


def _read(root, path, digest):
    data = (root / path).read_bytes()
    _need(sha256(data).hexdigest() == digest, path)
    return json.loads(data)


def _chain(root):
    # The last acceptance binds each prior acceptance and its small proof.
    digest = 'e617e832afdf50f92c73582f75eac91991f508bd0b09efcc598a997603512d3d'
    chain = {}
    for name in reversed(STAGES):
        path = 'analysis/terminal-' + name + '.json'
        doc = _read(root, path, digest)
        chain[name] = doc
        digest = doc['previous_acceptance']['sha256']
    return [chain[name] for name in STAGES]


def _front(root, ref, proof):
    """Follow only inline scalar/list/dict and shared nodes of the v2 delta.

    See tools/terminal_unit_frontends_delta.py decode(). Never substitute a
    parent value or chunk. The accepted deltas are each under 28 MiB decoded.
    """
    path = root / ref['path']
    _need(sha256(path.read_bytes()).hexdigest() == ref['sha256'], path)
    with gzip.open(path) as f:
        head = json.loads(f.readline(4096))
        case = json.loads(f.readline(28 << 20))
    data = case['evidence']
    _need(head['kind'] == 'header' and case['kind'] == 'case' and data['schema_version'] == 2, path)

    def value(node):
        kind, payload = node
        if kind == 'n':
            return value(data['shared'][payload])
        if kind == 'a':
            return [entry for part in payload for entry in value(part)]
        if kind == 'd':
            return dict(payload)
        _need(kind in ('v', 'l'), kind)
        return payload

    unit = value(value(data['node'])['unit_frontends'])
    execution = value(unit['execution'])
    writes = [value(n) for n in value(execution['write_PCs'])]
    transactions = value(execution['transactions'])
    _need(len(transactions) == proof['transactions'] and writes == sorted(set(writes)), path)
    pc = 0x41F410
    index = writes.index(pc)
    for i, transaction in enumerate(transactions):
        for j, node in enumerate(value(value(transaction)['events'])):
            event = value(node)
            changes = value(event['CPU_changes'])
            if 'EIP' not in changes or value(changes['EIP']) != pc + 6:
                continue
            boundary = value(event['boundary'])
            _need(value(boundary['import_slot']) == 0x5922C4 and not value(event['continues_guest'])
                  and not value(event['stop']), path)
            return dict(source=ref, name=case['name'], write_index=index, pc=pc,
                        transaction=i, event=j, slot=value(boundary['import_slot']),
                        adapter=value(event['pc']), resumed=value(changes['EIP']))
    raise ValueError('Missing original text length platform receipt')


def _task(root, ref):
    # Byte offsets in the *decoded* stream of this one SHA-pinned source.
    # Each slice starts at cases[i].terminal_task_completion.events and ends
    # before GPU_APIs. Skip the repeated memory snapshots in bounded blocks.
    path = root / ref['path']
    digest = sha256()
    with path.open('rb') as source:
        for block in iter(lambda: source.read(4 << 20), b''):
            digest.update(block)
    _need(digest.hexdigest() == ref['sha256'], path)
    out = []
    with gzip.open(path) as stream:
        for case, (start, offset) in enumerate(((12971495534, 14483535487), (28589924777, 30262603321))):
            for pos, marker in ((start, b'"terminal_task_completion":{"prefix":'), (offset, b'"events":')):
                while stream.tell() < pos:
                    _need(stream.read(min(4 << 20, pos - stream.tell())), path)
                _need(stream.read(len(marker)) == marker, pos)
            raw = stream.read(4999191 - len(marker))
            _need(stream.read(12) == b',"GPU_APIs":', offset)
            events = json.loads(raw)
            selected = []
            for j, event in enumerate(events):
                if event['entry'] not in (0x56DE40, 0x41F890):
                    continue
                before, after = event['before_CPU'], event['after_CPU']
                selected.append(dict(index=j, entry=event['entry'], caller=event['caller'],
                                     receiver=event['receiver'], args=event['args'],
                                     before_EIP=before['EIP'], after_EIP=after['EIP'],
                                     before_ESP=before['ESP'], after_ESP=after['ESP']))
            out.append(dict(case=case, offset=offset, sha256=sha256(raw).hexdigest(),
                            event_count=len(events), calls=selected))
    return dict(source=ref, cases=out)


def _extract(root):
    docs = _chain(root)
    fronts = [_front(root, source['artifacts'][1], docs[-1]['independent_proofs'][i])
              for i, source in enumerate(docs[-1]['sources'])]
    result = dict(task=_task(root, docs[1]['source_report']), frontends=fronts)
    return json.dumps(result, ensure_ascii=False, sort_keys=True, separators=(',', ':')).encode()


def _cases(root, path, digest):
    doc = _read(root, path, digest)
    _need(doc['source_image_sha256'] == IMAGE, path)
    for case in doc['cases']:
        _need(case['live_witness'] is False and not case['authorizes_persistent_write'], case['name'])
    return doc


def _result(root, sites, branches):
    path = 'analysis/battle-result-control-v1-20261002.json'
    report = _cases(root, path, 'a939afc5d35119498d1b8b68f04bc2fac09c01809ea52b0f2e9fa82673a0f0c9')
    stubs = {s['va'] for s in report['additional_stub_manifest']}
    prep = ['0x4bd210', '0x4bca40', '0x4bbd40']
    _need(set(prep + ['0x4db120']) <= stubs and not stubs.intersection({'0x4bd620', '0x4bd590'}), path)
    names = ['确认就绪', '7F4491=1，7F4505=0', '日期 15/4', '无确认', '音频未就绪']
    for i, c in enumerate(report['cases']):
        events, visited = c['result_events'], c['visited_original_addresses']
        native = [(e['va'], e['caller_return_va']) for e in events if e['kind'] == 'native_entry']
        done = i < 3
        _need(c['bounded_stop'] == (not done) and c['result_phase'] == (4, 0, 0, 2, 3)[i]
              and c['requested_state'] == (10 if done else 11) and not c['preparation_resolved'], c['name'])
        _need([e['va'] for e in events if e['kind'] == 'unresolved_preparation'] == ([] if i == 1 else prep)
              and ('0x4bbcc0' in visited) == (i != 1) and ('0x4bab60' in visited) == (i not in (1, 2))
              and c['skip_display'] == (i in (1, 2)), c['name'])
        _need(all((va in visited) == done for va in ('0x4bd6ba', '0x4bd620', '0x4bd590', '0x4bd6cf',
                                                     '0x4bd6bd', '0x4bd645', '0x4bd6d4'))
              and any(e.get('vtable') == '0x5a0dfc' for e in c['dispatch_events']), c['name'])
        pairs = [('0x4bd620', '0x4bd6bd'), ('0x4bd590', '0x4bd645')]
        _need([e for e in native if e[0] in ('0x4bd620', '0x4bd590')] == (pairs if done else [])
              and any(e.get('state') == 10 and e.get('caller_return_va') == '0x4bd6d4'
                      for e in c['dispatch_events']) == done, c['name'])
        route = '绕过准备' if i == 1 else '4BBCC0 依次调用评级、掉落、点数替代函数'
        route += '，跳过显示' if c['skip_display'] else '，进入 4BAB60'
        exit_note = '4BD620 → 4BD590，随后请求 10' if done else f"测试止于阶段 {c['result_phase']}，未请求 10"
        branches.append(['战果任务', names[i], '强制 4BD660', route, exit_note,
                         '准备、输入、音频和调度含 stub，未核发奖励。', path, f'cases[{i}]'])
    sites.append(['4BD6BA', '4BD620', '隔离实到', '战果任务', '强制 4BD660，含外围 stub',
                  '5A0DFC+4。3 例入口栈顶为 4BD6BD，再调 4BD590，返回地址 4BD645。缺确认、音频未就绪均未到。',
                  path, 'cases[0].result_events[51]、cases[1].result_events[2]、cases[2].result_events[6]'])


def _adv(root, sites, branches):
    path = 'analysis/adv-chapter-v1-20261002.json'
    report = _cases(root, path, '92e398d84d052b62207fd9d334208992eee8ed85b6b618511603f65738a1a54a')
    _need(any(s['va'] == '0x4d1a40' and s['meaning'] == 'task_destructor'
              for s in report['task_stub_manifest']), path)
    for i, c in enumerate(report['cases']):
        completed = c['chapter_completed']
        _need(completed == (i == 0) and completed == all(c['synthetic_readiness'].values())
              and c['pending_flag'] == completed and c['pending_state'] == (7 if completed else 0)
              and c['active_path'] == ('chapter021.ybc' if completed else 'chapter020.ybc'), c['name'])
        _need(all((hex(pc) in c['visited_original_addresses']) == completed for pc in (0x439E99, 0x439EC2, 0x4D1B1A))
              and '0x4d1a40' not in c['visited_original_addresses']
              and c['stub_calls'].get('task_destructor', 0) == int(completed)
              and c['stub_calls'].get('critical_section', 0) == 2 * completed, c['name'])
        reason = ['三项就绪', '按键未就绪', '界面未就绪', '淡出未就绪'][i]
        branches.append(['剧情章节', reason, '强制 4D1A80', ' → '.join(e['path'] for e in c['loads']),
                         '请求 7，触发析构 stub' if completed else '停在等待，未触发请求或析构',
                         '人工设置就绪条件和虚表。未启动学校任务。', path, f'cases[{i}]'])
    for pc, note in [('439E99', '进入临界区'), ('439EC2', '离开临界区'),
                     ('4D1B1A', '5C306C+4 指向 4D1A40，该入口由 task_destructor 接管，未执行原析构体')]:
        pos = report['cases'][0]['visited_original_addresses'].index(hex(int(pc, 16)))
        sites.append([pc, '', '隔离 stub', '剧情章节', '强制 4D1A80，预置虚表', note + '。仅章节完成例命中。',
                      path, f'cases[0].visited_original_addresses[{pos}]'])

    path = 'analysis/adv-return-state-v1-20261002.json'
    report = _cases(root, path, 'b8b93554b9a459b0c01bab7d21c70d2fca31aacd09ee0157b8aa360c0eb09ef6')
    for i, c in enumerate(report['cases']):
        arg, state, busy = c['loader_parameter'], c['initialized']['next_task_state'], c['synthetic_vm_busy']
        request = not busy and state != -1
        _need(c['synthetic_initial_next_task_state'] == 7 and state == (7 if arg == 127 else arg)
              and c['bounded_stop'] == busy and c['pending_flag'] == request
              and c['pending_state'] == (state if request else 0) and not c['adv_script_executed']
              and c['stub_calls'].get('task_destructor', 0) == int(not busy)
              and ('0x4d1b1a' in c['visited_original_addresses']) == (not busy), c['name'])
        result = f'请求 {state}' if request else '无后继请求'
        branches.append(['剧情后继', f"参数 {arg}，VM {'忙' if busy else '结束'}", '强制 4CE560、4D1A80',
                         f'7E0F04 初值 7，装载后为 {state}', result + ('，仍在等待' if busy else '，调用析构 stub'),
                         '模拟 VM 忙闲，未执行章节内容。', path, f'cases[{i}]'])


def _school(root, sites, branches):
    path = 'analysis/school-boot-v1-20261003.json'
    report = _cases(root, path, '1537a81c4d92732464a1ce8182628b1e07a9b85ce469598784707da86514359a')
    fonts = [('49F7CF', '工作室'), ('4B8B9B', '个人任务构造'), ('4A5AE3', '班级任务初始化')]
    for i, c in enumerate(report['cases']):
        ready = i < 2
        _need(c['group_initialized'] == c['person_resource_initialized'] == ready
              and c['person_idle_yields'] == 2 * ready and not c['interactive_school_ready']
              and c['stub_calls']['workroom_create_font'] == 1
              and c['stub_calls'].get('school_create_font', 0) == 2 * ready, c['name'])
        _need([hex(int(pc, 16)) in c['visited_original_addresses'] for pc, _ in fonts] == [True, ready, ready], c['name'])
        branches.append(['校务入口', ['首次', '人为设置已到访', 'CH002 淡出等待'][i], '隔离任务驱动',
                         '工作室任务已调用字体接口', '班级菜单前停止，个人任务空转两次' if ready else '未到学校字体调用',
                         '字体、图形与任务调度含 stub，未测试交互。', path, f'cases[{i}]'])
    for pc, phase in fonts:
        pos = report['cases'][0]['visited_original_addresses'].index(hex(int(pc, 16)))
        sites.append([pc, '', '隔离 stub', phase, '隔离任务驱动', '5920A0 指向字体替代函数。' +
                      ('3 例均到。' if pc == '49F7CF' else '2 例到，CH002 等待例未到。'),
                      path, f'cases[0].visited_original_addresses[{pos}]'])


def _cached(root):
    with gzip.open(root / EXTRACT) as f:
        data = f.read(4096)
    _need(sha256(data).hexdigest() == '7b6a8cc738c6c1ee29b3f5bd680a4f3e86a81c4fd992aa9f283eb9864c0f2328', EXTRACT)
    return data


def _terminal(root, sites, branches):
    docs = _chain(root)
    receipt = json.loads(_cached(root))
    _need(receipt['task']['source'] == docs[1]['source_report'], 'task completion source')
    proofs = []
    for doc in docs[:4]:
        ref = doc['independent_proof']
        proof = _read(root, ref['path'], ref['sha256'])
        _need(proof['source_report'] == doc['source_report'] and proof['complete_cumulative_digests_reproduced']
              and not proof['rewards_complete'] and tuple(c['name'] for c in proof['cases']) == NAMES, ref)
        proofs.append(proof)

    last = docs[4]
    wait = last['boundaries']
    _need(last['accepted'] and wait['wait_entry'] == '0x422360' and not wait['wait_first_instruction_executed']
          and wait['wait_original_caller_return'] == '0x453CB5' and wait['pending_outer_result'] == 1, 'wait')
    for i, name in enumerate(NAMES):
        def add(stage, step, observation, end, boundary, path=None):
            path = path or docs[stage]['independent_proof']['path']
            branches.append([step, name, '隔离帧驱动', observation, end, boundary, path,
                             'source_proof' if stage == 4 else f'cases[{i}]'])

        script, task, stage, prefix = [p['cases'][i] for p in proofs]
        t, source = script['timing'], script['source']
        pc = t['VM_PC']
        _need(source['special19_not_advanced'] and source['commands'][-1]['opcode'] == 19
              and source['commands'][-1]['PC'] == pc == source['termination_PC']
              and (t['VM_active'], t['VM_wait'], t['task_phase'], t['task_status']) == (0, 0, 4, 2), name)
        add(0, '战术脚本', f"T0004 第 {source['segment']} 段，末条 19 停在 PC {pc}（十进制）",
            '活动、等待均归零，任务阶段 4、状态 2', '驱动指定帧入口。任务尚未完成。')

        t, evidence = task['timing'], receipt['task']['cases'][i]
        _need(t['VM_PC'] == pc and t['completion_flags'] == [1, 1] and t['task_return'] == 1
              and (t['complete_frames'], t['task_phase'], t['task_status']) == (2, 6, 3)
              and task['source']['groups'] == [g for g in range(10, 89) if g != 20]
              and task['added']['all_original_call_event_bytes_CPU_and_ABI_verified']
              and evidence['event_count'] == task['added']['original_call_events'] and evidence['case'] == i, name)
        calls = evidence['calls']
        _need([r['index'] for r in calls] == [27, 28, 36, 37], name)
        for outer, inner in zip(calls[::2], calls[1::2]):
            _need(outer['args'] == [inner['receiver'], 84, 1, 0x41F890] and inner['args'] == []
                  and inner['before_ESP'] < outer['before_ESP'], name)
            for event, entry, ret, pop in ((outer, 0x56DE40, 0x41F2DE, 20), (inner, 0x41F890, 0x56DE9E, 4)):
                _need(event['entry'] == event['before_EIP'] == entry and event['caller'] == event['after_EIP'] == ret
                      and event['after_ESP'] == event['before_ESP'] + pop, name)
        add(1, '战术任务', '再运行两帧。资源组 10 至 88 跳过 20，调用两次数组析构',
            '阶段 6、状态 3，+171 和 +172 均为 1，返回 1', '未新增脚本入口，尚未消费外层结果。')

        t, summary = stage['timing'], stage['forward_summary']
        kind, config, mode = [summary[k] for k in ('result_type', 'result_configuration', 'animation_mode')]
        _need([config, mode] == stage['source']['result_types'][str(kind)] and t['complete_frames'] == 349
              and t['selector_sequence'] == [5, 15, 16, 17, 18, 19, 20] and t['freeze_EAX'] == 1
              and t['result_handoff'] == '0x454793->0x473860->0x454798', name)
        add(2, '战术阶段', f'类型 {kind}，配置 {config}，动画模式 {mode}。349 帧，选择值 5 → 15 至 20',
            '454793 直接调用 473860，返回 454798，EAX=1', '直接调用单列，未计入间接目标。')

        front = prefix['forward_summary']['frontend_frontier']
        _need(front == docs[3]['boundaries']['case_frontiers'][i] and not proofs[3]['original_wait_reached'], name)
        add(3, '战术退出前段', ['缺少单位图像资源', '状态栏遇到最大 MP 为零'][i],
            f"停在 {front['entry']:06X} 指令前", '该指令没有执行。尚未进入等待。')

        ref = last['independent_proofs'][i]
        detail = _read(root, ref['report']['path'], ref['report']['sha256'])
        proof = detail['source_proof']
        entry = receipt['frontends'][i]
        _need(detail['source_and_fresh_case_verified'] and proof['final_trace'] == ref['final_trace']
              and proof['natural_result_callers'] == [0x454798] and proof['original_wait_reached']
              and not proof['wait_body_executed'] and not proof['outer_result_consumed']
              and entry['name'] == name and entry['source'] in detail['source_artifacts']
              and entry['pc'] == 0x41F410 and entry['slot'] == 0x5922C4 and entry['resumed'] == 0x41F416, name)
        add(4, '战术等待', '后续两例从头重建。453CB0 调用 422360，栈顶返回地址 453CB5',
            '到达等待入口，待消费值为 1', '等待体首条未执行。与强制 4BD660 的战果组分开。', ref['report']['path'])

    sites.extend([
        ['56DE9B', '41F890', '隔离实到', '战术任务', '强制帧入口 454CF0，平台适配',
         '每例两次。56DE40 的数组步长 84、数量 1、回调 41F890。入口与返回 EIP、栈变化吻合，返回 56DE9E。',
         EXTRACT, 'task.cases[0/1].calls，原 events[27–28,36–37]'],
        ['41F410', '', '隔离平台转接', '战术纹理', '隔离驱动，原接口由宿主转接',
         '记录间距 16 时检查 Dm-No-MakeTex。两例写入 PC 集合都含调用点。平台记录槽 5922C4（lstrlenA），恢复至 41F416。',
         EXTRACT, 'frontends[0/1]，原 write_PCs[1650]、transactions[4878/4996].events[1]'],
    ])


def handoff_tables(root, image, db):
    """Append-only companion to the fifth review. Preserve its original labels."""
    _need(sha256(image).hexdigest() == IMAGE, 'hermit_game.exe')
    _need(image[0x1F404:0x1F410].hex() == '83fa1075348bf46834475900'
          and image[0x194734:0x194742] == b'Dm-No-MakeTex\0', '41F410')
    for table, expected in ((0x5A0DFC, (0x4BD660, 0x4BD620)), (0x5C306C, (0x4D1A80, 0x4D1A40))):
        _need(struct.unpack_from('<II', image, table - 0x400000) == expected, hex(table))
    for pc, target in ((0x4BD640, 0x4BD590), (0x4BD6CF, 0x439E30), (0x41F2D9, 0x56DE40),
                       (0x454793, 0x473860), (0x453CB0, 0x422360)):
        op, offset = struct.unpack_from('<Bi', image, pc - 0x400000)
        _need(op == 0xE8 and pc + 5 + offset == target, hex(pc))
    sites, branches = [], []
    for collect in (_result, _adv, _school, _terminal):
        collect(root, sites, branches)
    old = {r[0]: r for r in db[43][2]}
    for row in sites:
        pc = row[0]
        baseline = old[pc]
        start = int(pc, 16) - 0x400000
        if baseline[8] == '固定槽':
            expected = b'\xff\x15' + struct.pack('<I', int(baseline[9].split('[')[1][:-1], 16))
        else:
            expected = b'\xff\x55\x14' if pc == '56DE9B' else b'\xff\x52\x04'
        _need(baseline[7] == 'call' and image[start:start + len(expected)] == expected
              and baseline[2] == ('未取连续目标' if pc == '56DE9B' else '无执行记录'), pc)
        row.insert(3, baseline[2])
    _need(len(old) == 3475 and len({r[0] for r in sites}) == 9 and len(branches) == 27, 'handoff totals')
    return [
        ['交接调用', '间接点 映像内实到 证据 五版状态 阶段 执行条件 核对 档案 位置', sorted(sites), [2, 3, 4],
         '9 处均为隔离记录。实到须有调用后返回地址与原函数入口事件。stub 只证明替代函数接管。记录中的地址集合没有调用顺序。'],
        ['交接分支', '阶段 条件 入口 过程 结果 边界 档案 位置', branches, [0, 2],
         '每行是一份报告中的一个条件。各组由驱动启动，不能跨报告拼成自然整局。战术脚本停止、任务返回、外层等待、战果处理各有边界。'],
    ]


if __name__ == '__main__':
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check-source', action='store_true', required=True,
                        help='Stream original local evidence and compare the complete extract.')
    parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    _need(_extract(root) == _cached(root), EXTRACT)
    print('Handoff extract verified')
