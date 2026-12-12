"""Evidence from frozen original-process samples and original x86 emulations.

Rows count retained records per file and evidence class. The path is the first
example, with zero-based indexes. Snapshots can repeat and visited is a set per
phase. Neither is an invocation count. No execution of the game or old probes.
"""
from hashlib import sha256
import gzip
import json
import struct

from capstone import Cs, CS_ARCH_X86, CS_MODE_32


IMAGE = '588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005'

# Fixed witnesses spanning the different observed PC / return-site sets. In
# particular, a diagnostic with accepted=false can contain valid *samples*.
# This does not turn it into an accepted replay. In the second cohort the
# observer drove game roots or prepared a scene, possibly after early samples.
NATIVE = (
    'terminal-school-handoff-guest-v5-20261109.json.gz',
    'terminal-school-handoff-guest-v4-20261108.json.gz',
    'terminal-school-handoff-guest-v3-20261108.json.gz',
    'terminal-startup-handoff-v2-20261107.json.gz',
    'terminal-original-wait-etw-v1-20261109.json.gz',
    'terminal-host-menu-dxgi-v2-20261112.json.gz',
    'terminal-menu-handoff-v5-20261107.json.gz',
    'terminal-menu-handoff-v2-20261107.json.gz',
    'terminal-school-handoff-v2-20261107.json.gz',
)
DRIVEN = (
    'school-native-dialogue-76-v3-20261021.json.gz',
    'school-native-dialogue-76-v5-20261021.json.gz',
    'school-native-dialogue-76-v6-20261021.json.gz',
    'school-native-dialogue-76-v8-20261021.json.gz',
    'school-native-dialogue-76-v9-20261022.json.gz',
    'school-native-dialogue-76-v10-20261022.json.gz',
    'school-native-dialogue-76-v11-20261022.json.gz',
    'school-native-dialogue-held-76-v3-20261022.json.gz',
    'school-native-dialogue-held-76-v4-20261022.json.gz',
    'school-native-scene-76-v8-20261021.json.gz',
    'school-native-scene-77-v1-20261021.json.gz',
    'school-scheduler-lifetime-native-v1-20261021.json',
    'school-scene-bootstrap-yield-v3-20261021.json.gz',
    'terminal-scene-owner-v3-20261107.json.gz',
    'terminal-scene-auto-v4-20261107.json.gz',
)


def _check(ok, name):
    if not ok:
        raise ValueError(f'Historical x86 evidence mismatch in {name}')


def _objects(value, path=''):
    """Recurse only into structured data. Never search text or memory dumps."""
    if isinstance(value, dict):
        yield path, value
        if 'context_hex' in value and 'chain' in value:
            return
        for key, item in value.items():
            if key in ('instruction_counts', 'instruction_runs'):
                continue
            if isinstance(item, (dict, list)):
                yield from _objects(item, path + '.' + key if path else key)
    elif isinstance(value, list):
        for i, item in enumerate(value):
            if isinstance(item, (dict, list)):
                yield from _objects(item, f'{path}[{i}]')


def _returns(image, sites):
    # FF /2 is variable length. FF /4 jumps have no return address.
    md = Cs(CS_ARCH_X86, CS_MODE_32)
    result = {}
    for a in sites:
        off = a - 0x400000
        pc, size, op, _ = next(md.disasm_lite(image[off:off+15], a))
        _check(pc == a and op in ('call', 'jmp'), hex(a))
        if op == 'call':
            _check(a + size not in result, hex(a))
            result[a + size] = a
    return result


def _samples(report, returns, label, add, paired):
    # tools/school_startup_lifetime.py frozen() and the original verification
    # in tools/school_native_scene_verification.py. Keep only the linked prefix
    # within 1 MiB of ESP. A sampled saved return is weaker than a sampled EIP.
    for path, frame in _objects(report):
        if 'context_hex' not in frame or 'chain' not in frame:
            continue
        raw = bytes.fromhex(frame['context_hex'])
        _check(len(raw) == 716 and frame['tid'] > 0, path)
        bp, pc, sp = struct.unpack_from('<II8xI', raw, 180)
        _check((bp, pc, sp) == (frame['EBP'], frame['EIP'], frame['ESP']), path)
        add(pc, label + 'EIP', path + '.EIP')
        for i, item in enumerate(frame['chain']):
            if item['bp'] != bp or not (sp <= bp < sp + 0x100000 and bp < item['saved_bp'] < bp + 0x100000):
                break
            ret = item['return_va']
            if ret in returns:
                field = f'{path}.chain[{i}].return_va={ret:06X}'
                if ret == 0x8496b1:
                    # No assumption that a saved return is an entry-PC sample.
                    prefix = [e['return_va'] for e in frame['chain'][max(i-3, 0):i]]
                    if prefix == [0x8357c6, 0x83586c, 0x836086]:
                        field += ' (8357C6 83586C 836086)'
                add(returns[ret], label + '返回链', field)
                if i:
                    paired(returns[ret], label, frame['chain'][i-1]['return_va'], field)
            bp = item['saved_bp']


def history(root, image, functions, sites, *, inner=(), inner_calls=(), frames=None):
    """Read only the selected reports. No historical report is modified."""
    _check(sha256(image).hexdigest() == IMAGE, 'analysis/hermit_game.exe')
    returns = _returns(image, sites.union(inner_calls))
    out = {}

    def paired(pc, label, before, field):
        if frames is None or pc not in sites:
            return
        key = pc, label, before, name
        if key not in frames:
            frames[key] = [field, 0]
        frames[key][1] += 1

    def read(name, digest=None):
        path = root / 'analysis' / name
        raw = path.read_bytes()
        if digest is not None:
            _check(sha256(raw).hexdigest() == digest, name)
        return json.loads(gzip.decompress(raw) if name.endswith('.gz') else raw)

    def add(pc, level, path, count=1, target=None):
        if level.startswith('原生截面') and pc in inner:
            _check(pc == 0x8496ac and level.endswith('返回链'), f'New sample at {pc:X} {name} {path}')
            pc = 0x8495e3
            level += '·内部8496AC'
        if pc not in functions and pc not in sites:
            return
        _check(type(count) is int and count > 0, path)
        key = pc, name, level, target
        if key not in out:
            role = '函数体' if pc == 0x8495e3 else '入口' if pc in functions else '调用点'
            out[key] = [f'{pc:06X}', role, level,
                        'analysis/' + name, path, 0, '' if target is None else f'{target:06X}']
        out[key][5] += count

    for name in NATIVE + DRIVEN:
        doc = read(name)
        if name.startswith('terminal-'):
            _check(doc['original']['sha256'] == IMAGE, name)
            if name in NATIVE:
                _check(not doc.get('host_game_roots_called') and not doc.get('probe', {}).get('host_game_calls'), name)
        else:
            _check(doc['source_contract']['source_sha256'] == IMAGE, name)
        label = '原生截面·' if name in NATIVE else '原生截面·强制组·'
        _samples(doc, returns, label, add, paired)
        del doc

    # Only these two ordered traces have a checked, observed in-image callee.
    # No adjacency inference across phases or across an import / host adapter.
    for name in ('school-upstream-factory-trajectory-v2-20261019.json',
                 'school-window-startup-trajectory-v3-20261020.json'):
        doc = read(name)
        _check(doc.get('source_contract', doc)['source_image_sha256'] == IMAGE, name)
        for path, step in _objects(doc['cases'], 'cases'):
            runs = step.get('instruction_runs', [])
            for i, item in enumerate(runs):
                pc = item['va']
                if pc not in functions and pc not in sites:
                    continue
                loc = f'{path}.instruction_runs[{i}]'
                level, target = '原指令隔离·连续指令', None
                if pc == 0x412c70:
                    _check(i == 0 and path.endswith('.allocation'), loc)
                    level = '原指令隔离·强制入口'
                elif pc in (0x56ddee, 0x424a1b):
                    target = runs[i + 1]['va']
                    if pc == 0x56ddee:
                        _check(target == 0x41d2e0 and any(int(e['va'], 16) == target and
                               returns.get(int(e['return_va'], 16)) == pc for e in step['native']['entries']), loc)
                    else:
                        _check(target == 0x450d30 and any(returns.get(int(e['return_va'], 16)) == pc
                               for e in step['native_returns']), loc)
                    loc += ' → [+1]'
                add(pc, level, loc, item['count'], target)

    # terminal_native_owner_probe.py code() counts original instructions
    # before handing off API calls to its helper. The x86 CPU itself is emulated.
    for name in ('terminal-native-owner-preflight-v1-20261113.json.gz',
                 'terminal-scene-dc-preflight-v2-20261113.json.gz'):
        doc = read(name)
        _check(doc['original']['sha256'] == IMAGE, name)
        roots = {r['entry'] for r in doc['roots'] if r['entry'] == r['before']['cpu']['EIP']}
        for i, item in enumerate(doc['instruction_sites']):
            pc = item['pc']
            if pc in functions or pc in sites:
                code = bytes.fromhex(item['hex'])
                off = pc - 0x400000
                _check(code and image[off:off+len(code)] == code and (pc not in functions or pc in roots), name)
                level = '原指令隔离·强制入口' if pc in roots else '原指令隔离·指令计数'
                add(pc, level, f'instruction_sites[{i}]', item['count'])

    # Only the emulated callback body in this symbolic model, never the
    # original_API_sequence, stopped-before addresses, or static contract.
    name = 'terminal-window-destruction-model-v1-20261114.json.gz'
    doc = read(name)
    _check(doc['source_contract']['image']['sha256'] == IMAGE and not doc['native_executed'], name)
    for i, case in enumerate(doc['cases']):
        for j, callback in enumerate(case['callback_records']):
            for k, item in enumerate(callback['instruction_runs']):
                add(item['va'], '原指令隔离·模型回调/stub',
                    f'cases[{i}].callback_records[{j}].instruction_runs[{k}]', item['count'])

    # school_retained_rendering.py continuation_code() excludes stop PCs and
    # external methods, checks the image bytes, then increments vm_instructions.
    def counts(step, path):
        for j, item in enumerate(step['instruction_counts']):
            pc = item['va']
            if pc not in functions and pc not in sites:
                continue
            level = '原指令隔离·指令计数'
            if pc in functions:
                _check(step['before_cpu']['EIP'] == pc, path)
                level = '原指令隔离·强制入口'
            add(pc, level, f'{path}.instruction_counts[{j}]', item['count'])

    name = 'school-task-frame-fifth-class-v1-20261021.json.gz'
    report = read(name)['case']
    _check(report['source_sha256'] == IMAGE and not report['initialization']['original_code_modified'], name)
    for phase, stage in report['startup'].items():
        if not isinstance(stage, dict):
            continue
        path = 'case.startup.' + phase
        if 'native' in stage:
            stage, path = stage['native'], path + '.native'
        # Startup hooks collect sorted sets. A second execution in the same
        # phase does not create a second record. Use just one representation.
        field = 'visited' if 'visited' in stage else 'instruction_trace'
        for j, pc in enumerate(stage.get(field, [])):
            add(pc, '原指令隔离·启动阶段/平台适配', f'{path}.{field}[{j}]')
    for i, step in enumerate(report['steps']):
        counts(step['result'], f'case.steps[{i}].result')

    # The retained continuation names its image through a two-link manifest.
    proof = read('school-retained-scheduler-source-analysis-v1-20261024.json')
    _check(proof['source_image_sha256'] == IMAGE, 'scheduler source')
    matrix = read('school-retained-scheduler-matrix-v1-20261024.json', proof['source_matrix_sha256'])
    name = 'school-retained-scheduler-matrix-v1-20261024-fifth_class-76.json.gz'
    ref = next(r for r in matrix['case_reports'] if r['path'] == 'analysis/' + name)
    retained = read(name, ref['sha256'])
    for path, step in _objects(retained):
        if 'instruction_counts' in step and 'instruction_sha256' in step:
            counts(step, path)

    name = 'school-world-script-preflight-v1-20261016.json.gz'
    doc = read(name)
    _check(doc['source_contract']['source_image_sha256'] == IMAGE, name)
    for i, case in enumerate(doc['cases']):
        actual = case['actual']
        for j, pc in enumerate(actual['visited']):
            if pc in sites:
                _check(any(returns.get(int(a['return_va'], 16)) == pc for a in actual['adapters']), name)
                add(pc, '原指令隔离·平台stub', f'cases[{i}].actual.visited[{j}]')

    # scene5_script_emulation.py frame() explicitly calls the original
    # callback, then records completion. The driver supplies the timing.
    name = 'scene5-script-execution-v3-20261002.json'
    doc = read(name)
    _check(doc['source_image_sha256'] == IMAGE and ['0x4cdf80', '0x4ce030'] in doc['native_function_ranges']
           and not any(int(r['va'], 16) == 0x4cdf80 for r in doc['effective_stub_manifest']), name)
    for i, case in enumerate(doc['cases']):
        for j, callback in enumerate(case['external_callbacks']):
            if callback['evidence_kind'] == 'synthetic_work_completion_callback' and callback['va'] == '0x4cdf80':
                add(0x4cdf80, '原指令隔离·强制回调/含stub', f'cases[{i}].external_callbacks[{j}]')
    return sorted(out.values())
