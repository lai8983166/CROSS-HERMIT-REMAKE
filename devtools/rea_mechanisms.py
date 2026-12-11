"""Offline REA/Ghidra cross-check for the second mechanism inventory.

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


def run(directory, package, remaining=False, recheck=False):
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
                if a in FOCUS:
                    call('procedure_callers', procedure='0x'+a)
                    call('xrefs', address='0x'+a)
                if i % 50 == 0:
                    print('functions', i+1, flush=True)
            for a in ([] if remaining or recheck else TABLES):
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


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--package', type=Path, default=PACKAGE)
    parser.add_argument('--remaining', action='store_true', help='inspect the other exported functions')
    parser.add_argument('--recheck', action='store_true', help='recheck six uncertain entry boundaries')
    parser.add_argument('--summarize', nargs='+', type=Path, metavar='DIR')
    opts = parser.parse_args()
    if opts.summarize:
        summarize(opts.summarize, opts.output)
    else:
        run(opts.output.resolve(), opts.package.resolve(), opts.remaining, opts.recheck)
