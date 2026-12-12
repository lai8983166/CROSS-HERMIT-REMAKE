"""Offline REA/Ghidra cross-check for the mechanism inventory.

From the repository root run python -B -m devtools.rea_mechanisms NEW_DIR
--package PATH_TO_rea-agents. Only run against the known local image.
"""
import argparse
import gzip
import hashlib
import json
import os
from pathlib import Path
import re

from tools.rea_native_pilot import evidence
from tools.rea_wait_chain import HiddenMCP, PACKAGE, ROOT, TARGET
from devtools.game_mechanisms import SHA

# Addresses are hypotheses from the earlier exports, not REA discoveries.
FOCUS = """
496410 496450 4964f0 496690 4967b0 4968b0 4969d0 48cd90 48ce60
441c10 442090 443080 4439d0 443ac0 445150 448490 44a310 44c200
4a3ca0 4a7d30 4a17b0 4a2ba0 4a24a0 4d3e90 4a5a60 4b5600 4b89a0 4b8d50
49f6c0 4b93c0 4bdac0 4bd870 4c1d30 4d1560 4c22b0 4ce8f0 4cd700
451d10 454fa0 455060 4551c0 4549d0 454bb0 454ab0 454af0 454c40
4d0fb0 4c61c0 432100 4326d0 436a20 436b40 436c80 436de0 4370d0 4373a0
46b470 46b130 46e520 46e730 46fd70 4697f0 475700 480a60
4826f0 482810 488bc0 48b080 48b1b0 48a380 48a730 4deaf0
490180 4902e0 490350 490a50 48ff70 48fe50 492320 492680 495130
434770 431dd0 430ba0 430df0
""".split()
TABLES = '5ffcb2 60bc78 6ad1d0 6b13f0 73bed0 74bed0 7a55fa 7aab16 7f4488 5ff7b8 5ff7c4'.split()


def seeds():
    entries = set(FOCUS)
    switches = set()
    for p in (ROOT/'analysis/decomp_all').glob('*.c'):
        src = p.read_bytes()
        if b'switch(' in src:
            switches.add(p.stem)
        if int(p.stem, 16) < 0x500000:
            entries.add(p.stem)
    return sorted(entries | switches), sorted(switches)


EXTRA = """
496390 4963d0 496410 496450 496490 451670 4653d0 4964f0 496690 4967b0 4968b0 4969d0
4a6f90 4a7c40 4a6460 4ab7a0 4b8d50 49e2b0 439e30 4d1a80 4ce210 4ce460 4ce4b0 4ce560 4ce8f0
4551c0 455060 4549d0 454fa0 436500 4327e0 432100 430400 496e70 496f10 4d0fb0
42c720 42e240 42ebc0 4c61c0 4c6330 4c23f0 4c2610 4c1eb0 4d6420
""".split()
DATA3 = '5a07fc 5a07e8 5a09e4 7e0f04 7a4a00 7a4ad8 7a4ae4 7d7c28 60bc78 49e4d3 4a7bd6'.split()


def pending():
    import subprocess
    baseline = subprocess.check_output(
        ['git','show','72ce64b3:docs/game_mechanisms.html'], cwd=ROOT).decode('utf8')
    tables = json.JSONDecoder().raw_decode(baseline.split('const db=',1)[1])[0]
    names = [r[0] for r in tables[20][2] if r[1]=='待找上游']
    if hashlib.sha256(' '.join(names).encode()).hexdigest() != (
            'cf0e45a47e5112425dfe18fb34c71c2ff5793a4dcadb363d2a114e0f7f718b59'):
        raise ValueError('Unexpected v2 cohort')
    return [name.lower() for name in names]


ACTIVE = """
434060 436500 432100 4327e0 430400 451d10 451bf0 4536c0 454980 4549d0 454bb0 454fa0 455060 4551c0
455560 455950 499da0 496bc0 496e70 496f10 497210 42d460 42c720 42ca20 42e240 42ebc0 4d0fb0
4ce460 4ce560 4ce8f0 4c23f0 4c2060 4c61c0 4c6330 4da860 4da8a0 4da8e0 448a30 44c200 44c270
460410 461a70 463250 4b8ff0 44f680 44f1e0 4a2980 4a8b50 4e2760 4e29e0 4e2720 4e2480 4e21f0
49e2b0 439e30 4373a0 456b20 4daae0 44be10 44c0a0 496d80 496e30 4a6f90
""".split()
FIELDS = """
7f4488 6ad1d0 60bc78 59a174 59a15c 59a168 7a49f8 7f4491 7f4504 7aa9ea 7a5bca 7a5bcc
606910 606912 809348 8093c0 74bed0 73bed0 7f8020 6000b0 5ffcb0 5ffcb2
""".split()


CONTEXT = """
438610 4388e0 438ad0 438ba0 437c90 44e9a0 47d210 4771d0 47e680 438d00 438f70
4a24a0 4a2ba0 49e930 49ee30 49f6c0 4a1570 4d3510 4a6a10 49e8b0
460040 460130 460300 45ecc0 461690 462e70 451670 4968b0 4ce030 4ce090 42faf0 42f730
4e26e0 44f1e0 4b8ff0 4a8b50 4e2760 451080 4549d0 4551c0 4da8e0 451d10
""".split()
MORE_FIELDS = '7a5308 7a5296 5ff720 7f448a 5ff95c 5ff95e 7a5bcb 7a5bce 7a5bd0 7d6a14 7d630c 7d630e'.split()


def residual():
    """Freeze membership before changing the review or its presentation order."""
    import subprocess
    baseline = subprocess.check_output(
        ['git','show','007c59c1:docs/game_mechanisms.html'], cwd=ROOT).decode('utf8')
    tables = json.JSONDecoder().raw_decode(baseline.split('const db=',1)[1])[0]
    names = sorted(r[0] for r in tables[27][2] if r[4]=='未见外部引用')
    if hashlib.sha256(' '.join(names).encode()).hexdigest() != (
            'fd06de3cf9cb1e8a7c82c5fd647c539118bf02389e4bea6095db735e0b96f2fe'):
        raise ValueError('Unexpected v3 cohort')
    return [name.lower() for name in names]


def run(directory, package, remaining=False, recheck=False, upstream=False, activation=False, runtime=False, transition=False, sweep=False, perimeter=False):
    def identity():
        if hashlib.sha256(TARGET.read_bytes()).hexdigest() != SHA:
            raise ValueError('Unrecognized game image')

    identity()
    if json.loads((package/'package.json').read_bytes())['version'] != '6.4.0':
        raise ValueError('Expected rea-agents@6.4.0')
    directory.mkdir(parents=True, exist_ok=False)
    addresses, switches = seeds()
    targets = list(dict.fromkeys(FOCUS+switches))
    if remaining:
        addresses = sorted(p.stem for p in (ROOT/'analysis/decomp_all').glob('*.c'))
        targets = sorted(set(addresses)-set(targets))
    if recheck:
        addresses = targets = '415570 837d03 572560 576b40 57de80 57e0f0'.split()
    elif upstream:
        addresses = targets = sorted(set(pending()+EXTRA))
    if activation:
        addresses = sorted(p.stem for p in (ROOT/'analysis/decomp_all').glob('*.c'))
        targets = sorted(set(residual()+ACTIVE))
        if len(addresses)!=5927 or set(targets)-set(addresses):
            raise ValueError(('export manifest',set(targets)-set(addresses)))
        if recheck:
            addresses = sorted(set(addresses)-set(residual()))
            targets = sorted(set(CONTEXT))
            if set(targets)-set(addresses):
                raise ValueError(('context roots',set(targets)-set(addresses)))
    if runtime:
        from devtools.mechanism_runtime import manifest
        addresses,targets,slots,cohort = manifest(ROOT,TARGET.read_bytes())
    if transition:
        from devtools.mechanism_transition import manifest
        addresses,targets,slots,cohort = manifest(ROOT,TARGET.read_bytes())
    if sweep:
        from devtools.mechanism_sweep import manifest
        addresses,targets,slots,cohort = manifest(ROOT,TARGET.read_bytes())
    if perimeter:
        from devtools.mechanism_sweep import secondary
        addresses,targets,slots,cohort = secondary(ROOT,TARGET.read_bytes())
    seed = directory/'roots.tsv'
    seed.write_text(''.join(f'0x{a}\tfunction\tcheck_{a}\n' for a in addresses),
                    encoding='utf8', newline='\n')
    env = {k: v for k, v in os.environ.items() if not k.startswith('REA_GHIDRA_')}
    for key in ('TEMP','TMP','USERPROFILE','APPDATA','LOCALAPPDATA'):
        child = directory/key
        child.mkdir()
        env[key] = str(child)
    env.update(GHIDRA_INSTALL_DIR='F:/ghidra/ghidra_12.1.3_PUBLIC',
               JAVA_HOME='C:/Program Files/Eclipse Adoptium/jdk-21.0.12.101-hotspot',
               REA_ANALYSIS_PROVIDER='ghidra', REA_GHIDRA_SEED_FILE=str(seed),
               REA_GHIDRA_STARTUP_TIMEOUT_MS='1200000')
    client = HiddenMCP(package/'scripts/rea.mjs', env, directory, 'C:/Program Files/nodejs/node.exe')
    with gzip.open(directory/'responses.gz', 'xt', encoding='utf8') as out:
        def call(name, **args):
            result = client.request('tools/call', {'name':name,'arguments':args}, 1350)
            data = evidence(result)
            if result.get('isError'):
                print('unavailable', name, args, str(data)[:140], flush=True)
                if name in ('open_binary','binary_session','binary_overview','close_binary'):
                    raise RuntimeError(name)
                return
            if name in ('open_binary','binary_session','binary_overview','close_binary'):
                print(name, flush=True)
                return
            if data['subject']['digest']['sha256'] != SHA or data['provider']['id'] != 'ghidra':
                raise ValueError('REA subject or provider mismatch')
            out.write(json.dumps([name, next(iter(args.values())), data['normalized_result']])+'\n')
            out.flush()

        opened = False
        try:
            print('seeds', len(addresses), 'switch roots', len(switches), flush=True)
            client.request('initialize', {'protocolVersion':'2025-03-26','capabilities':{},
                'clientInfo':{'name':'mechanism-review','version':'2'}}, 30)
            client.notify('notifications/initialized')
            call('open_binary', path=str(TARGET), provider_id='ghidra')
            opened = True
            call('binary_session', expected_package_version='6.4.0')
            call('binary_overview')
            for i, a in enumerate(targets):
                call('procedure_assembly', procedure='0x'+a)
                if activation:
                    call('procedure_callees', procedure='0x'+a)
                if activation or upstream or a in FOCUS or ((runtime or transition or sweep or perimeter) and a in cohort):
                    call('procedure_callers', procedure='0x'+a)
                    call('xrefs', address='0x'+a)
                if i % 50 == 0:
                    print('functions', i+1, flush=True)
            data_targets = [] if remaining or recheck else (DATA3 if upstream else TABLES)
            if activation:
                data_targets = residual()+MORE_FIELDS if recheck else FIELDS
            if runtime or transition or sweep or perimeter:
                data_targets = slots
            for a in data_targets:
                call('xrefs', address='0x'+a)
        finally:
            try:
                if opened:
                    call('close_binary')
            finally:
                if client.shutdown():
                    raise RuntimeError('REA exit')
    identity()


def summarize(sources, output):
    """Retain entry and direct-call evidence only. Never publish disassembly."""
    import struct
    image = TARGET.read_bytes()
    if hashlib.sha256(image).hexdigest() != SHA:
        raise ValueError('Image changed')
    bounds, references, stores = {}, [], []
    addresses = {p.stem.upper() for p in (ROOT/'analysis/decomp_all').glob('*.c')}
    assembly, queries, origins, overlaps = {}, {}, [], {}
    for folder in sources:
        stream = folder/'responses.gz'
        origins.append({'roots':hashlib.sha256((folder/'roots.tsv').read_bytes()).hexdigest(),
                        'results':hashlib.sha256(gzip.decompress(stream.read_bytes())).hexdigest()})
        with gzip.open(stream,'rt',encoding='utf8') as records:
            for line in records:
                kind, key, value = json.loads(line)
                fn = key[2:].upper()
                if kind != 'procedure_assembly':
                    queries.setdefault(fn,{})[kind] = value
                    continue
                if not value.lower().startswith(key.lower()+':'):
                    overlaps[fn] = value.split(':')[0]
                    continue
                if fn in assembly:
                    raise ValueError(('duplicate or ambiguous entry',fn))
                calls, indirect, branches, jumps = [], 0, 0, []
                lines = value.splitlines()
                for idx, instruction in enumerate(lines):
                    ref = re.fullmatch(r'0x([0-9a-f]+): (PUSH|MOV [^,]+,|JMP) 0x0*([0-9a-f]{6})',instruction)
                    if ref and ref[3].upper() in addresses and ref[3].upper()!=fn:
                        references.append([fn, ref[1].upper(), ref[2].split()[0], ref[3].upper()])
                    write = re.fullmatch(r'0x([0-9a-f]+): MOV (?:byte|word) ptr \[\w+ \+ 0x(117c3c|76c6)\], (.+)',instruction)
                    if write:
                        stores.append([fn,write[1].upper(),write[2].upper(),write[3]])
                    m = re.match(r'0x([0-9a-f]+): (CALL|J\w+)\s+(.+)',instruction,re.I)
                    if not m:
                        continue
                    va = int(m[1],16)
                    if m[2]=='CALL':
                        if re.fullmatch(r'0x[0-9a-f]+',m[3],re.I):
                            dst = int(m[3],16)
                            offset = va-0x400000
                            if (image[offset] != 0xe8 or
                                va+5+struct.unpack_from('<i',image,offset+1)[0] != dst):
                                raise ValueError(('call bytes',fn,instruction))
                            calls.append([f'{va:X}', f'{dst:X}'])
                        else:
                            indirect += 1
                    elif m[2]!='JMP':
                        branches += 1
                    elif '[' in m[3]:
                        site = f'{va:X}'
                        jumps.append(site)
                        if '*' in m[3]:
                            # Keep the comparison address only. Decode the guard
                            # and optional byte-index remap from the image later.
                            window = lines[max(0,idx-6):idx]
                            if any(': JA ' in x for x in window):
                                cmp = next(x for x in reversed(window) if ': CMP ' in x)
                                bounds[site] = cmp.split(':')[0][2:].upper()
                assembly[fn] = [len(value.splitlines()), branches, indirect, jumps, calls]
    report = dict(image=SHA,refs=references,stores=stores,engine='rea-agents 6.4.0 / Ghidra 12.1.3',inputs=origins,
                  schema=['lines','conditional_jumps','indirect_calls','memory_jumps','direct_calls'],
                  bounds=bounds,overlaps=overlaps,unavailable=sorted(addresses-assembly.keys()),entries=assembly,queries=queries)
    sites = {pc for fn, r in assembly.items() if fn not in overlaps for pc, _ in r[4]}
    print('REA',len(assembly),'unavailable',len(report['unavailable']),
          'overlaps',overlaps,'distinct E8 sites excluding overlaps',len(sites))
    with output.open('xb') as f:
        f.write(gzip.compress(json.dumps(report,sort_keys=True,separators=(',',':')).encode(),mtime=0))


def summarize_upstream(sources, output):
    """Keep structural evidence per entry, including negative results and provider aliases."""
    if hashlib.sha256(TARGET.read_bytes()).hexdigest() != SHA or len(sources) != 2:
        raise ValueError('Expected original image, broad run and small retry')
    cohort = pending()
    targets = set(cohort+EXTRA)
    inputs, queries = [], {}
    for i, folder in enumerate(sources):
        seed = (folder/'roots.tsv').read_bytes()
        raw = gzip.decompress((folder/'responses.gz').read_bytes())
        roots = {s.split('\t')[0][2:] for s in seed.decode().splitlines()}
        if roots != (set('415570 837d03 572560 576b40 57de80 57e0f0'.split()) if i else targets):
            raise ValueError('Seed manifest changed')
        inputs.append(dict(roots=hashlib.sha256(seed).hexdigest(),results=hashlib.sha256(raw).hexdigest()))
        for line in raw.splitlines():
            kind, key, value = json.loads(line)
            fn = key[2:]
            if i and fn not in ('576b40','57de80'):
                continue
            if kind=='procedure_assembly':
                if not value.lower().startswith(key.lower()+':'):
                    raise ValueError(('entry boundary',fn))
                value = [len(value.splitlines()),hashlib.sha256(value.encode()).hexdigest()]
            row = queries.setdefault(fn,{})
            if kind in row and value!=row[kind]:
                raise ValueError(('disagree',fn,kind))
            row[kind] = value
    if set(queries) != targets | set(DATA3):
        raise ValueError('Incomplete batch')
    entries = {}
    for fn in targets:
        q = queries[fn]
        entries[fn.upper()] = [*q['procedure_assembly'],q['procedure_callers'],q['xrefs']]
    report = dict(image=SHA,engine='rea-agents 6.4.0 / Ghidra 12.1.3',inputs=inputs,
                  cohort=hashlib.sha256(' '.join(cohort).upper().encode()).hexdigest(),
                  schema=['lines','assembly_sha256','callers','xrefs'],entries=entries,
                  data={k.upper():queries[k]['xrefs'] for k in DATA3})
    print('upstream',len(cohort),'entries',len(entries),'data',len(DATA3))
    with output.open('xb') as f:
        f.write(gzip.compress(json.dumps(report,sort_keys=True,separators=(',',':')).encode(),mtime=0))



def summarize_activation(sources, output):
    """Two seed populations. Save input digests, caller sets and instruction boundaries."""
    if len(sources)!=2 or hashlib.sha256(TARGET.read_bytes()).hexdigest()!=SHA:
        raise ValueError('Expected original image and two seed manifests')
    cohort = set(residual())
    exports = {p.stem for p in (ROOT/'analysis/decomp_all').glob('*.c')}
    prior = json.loads(gzip.decompress((ROOT/'analysis/game-mechanisms-rea-v3.json.gz').read_bytes()))
    runs = []
    for idx,folder in enumerate(sources):
        seed = (folder/'roots.tsv').read_bytes()
        raw = gzip.decompress((folder/'responses.gz').read_bytes())
        roots = {s.split('\t')[0][2:] for s in seed.decode().splitlines()}
        fn = set(CONTEXT) if idx else cohort|set(ACTIVE)
        expected = fn | (cohort|set(MORE_FIELDS) if idx else set(FIELDS))
        if roots!=(exports-cohort if idx else exports):
            raise ValueError('Unexpected activation seed list')
        xrefs,callers,callees,body,bounds = {},{},{},{},{}
        for line in raw.splitlines():
            method,addr,v = json.loads(line)
            name = addr[2:].upper()
            if method=='procedure_assembly':
                if not v.startswith(addr+':'):
                    raise ValueError(('entry',name))
                digest = hashlib.sha256(v.encode()).hexdigest()
                pcs = [int(l.split(':')[0],16) for l in v.splitlines()]
                if name.lower() in cohort:
                    if [len(pcs),digest]!=prior['entries'][name][:2]:
                        raise ValueError(('v3 body mismatch',name))
                    bounds[name] = [b-a for a,b in zip(pcs,pcs[1:])]
                else:
                    body[name] = [len(pcs),digest]
            else:
                if not isinstance(v,list):
                    raise ValueError((method,name))
                {'xrefs':xrefs,'procedure_callers':callers,'procedure_callees':callees}[method][name] = v
        if not (set(xrefs)=={n.upper() for n in expected} and
                set(callers)==set(callees)==(set(body)|set(bounds))=={n.upper() for n in fn}):
            raise ValueError('Missing REA responses')
        runs.append(dict(seeds=len(roots),manifest=hashlib.sha256(seed).hexdigest(),
                         results=hashlib.sha256(raw).hexdigest(),xrefs=xrefs,callers=callers,
                         callees=callees,context=body,pc_deltas=bounds))
    result = dict(image=SHA,engine=prior['engine'],runs=runs)
    print('activation',[(r['seeds'],len(r['callers']),len(r['xrefs'])) for r in runs])
    with output.open('xb') as f:
        f.write(gzip.compress(json.dumps(result,sort_keys=True,separators=(',',':')).encode(),mtime=0))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--package', type=Path, default=PACKAGE)
    parser.add_argument('--remaining', action='store_true', help='inspect the other exported functions')
    parser.add_argument('--recheck', action='store_true', help='recheck six uncertain entry boundaries')
    parser.add_argument('--summarize', nargs='+', type=Path, metavar='DIR')
    parser.add_argument('--upstream', action='store_true', help='repeat caller and xref queries on the v2 residual cohort')
    parser.add_argument('--activation', action='store_true', help='recheck v3 residual with all exports seeded')
    parser.add_argument('--runtime', action='store_true', help='recheck residual entries and indirect transfers')
    parser.add_argument('--transition', action='store_true', help='trace original task handoffs and unresolved slots')
    parser.add_argument('--sweep', action='store_true', help='review instruction coverage across all exports')
    parser.add_argument('--perimeter', action='store_true', help='check references outside the direct task graphs')
    opts = parser.parse_args()
    if sum((opts.activation,opts.remaining,opts.upstream,opts.runtime,opts.transition,opts.sweep,opts.perimeter))>1:
        parser.error('Choose one seed population')
    if (opts.runtime or opts.transition or opts.sweep or opts.perimeter) and opts.recheck:
        parser.error('Runtime review uses all export seeds')
    if opts.summarize and opts.perimeter:
        from devtools.mechanism_sweep import summarize_secondary
        summarize_secondary(ROOT,TARGET.read_bytes(),opts.summarize,opts.output)
    elif opts.summarize and opts.sweep:
        from devtools.mechanism_sweep import summarize
        summarize(ROOT,TARGET.read_bytes(),opts.summarize,opts.output)
    elif opts.summarize and opts.transition:
        from devtools.mechanism_transition import summarize
        summarize(ROOT,TARGET.read_bytes(),opts.summarize,opts.output)
    elif opts.summarize and opts.runtime:
        from devtools.mechanism_runtime import summarize_runtime
        summarize_runtime(ROOT,TARGET.read_bytes(),opts.summarize,opts.output)
    elif opts.summarize and opts.activation:
        summarize_activation(opts.summarize, opts.output)
    elif opts.summarize:
        (summarize_upstream if opts.upstream else summarize)(opts.summarize, opts.output)
    else:
        run(opts.output.resolve(), opts.package.resolve(), opts.remaining, opts.recheck, opts.upstream, opts.activation, opts.runtime, opts.transition,opts.sweep,opts.perimeter)
