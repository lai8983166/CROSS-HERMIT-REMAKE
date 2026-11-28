"""Reconstruct a prior January battle record from the full clear and changed floors."""
import argparse
import hashlib
import json
from pathlib import Path

DATA = Path(__file__).resolve().parents[1] / 'analysis' / 'm3-adventure48'


def restore(base, branch):
    record = dict(base)
    record['floors'] = base['floors'][:branch['prefix_floors']] + branch['suffix']
    raw = json.dumps(record, separators=(',', ':')).encode()
    if len(raw) != branch['bytes'] or hashlib.sha256(raw).hexdigest() != branch['sha256']:
        raise ValueError('Reconstructed battle record does not match the original bytes')
    return raw


if __name__ == '__main__':
    manifest = json.loads((DATA / 'branch-suffixes.json').read_bytes())
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('branch', choices=manifest['branches'], nargs='?')
    parser.add_argument('output', type=Path, nargs='?')
    args = parser.parse_args()
    if bool(args.branch) != bool(args.output):
        parser.error('Choose both a branch and an unused output path, or omit both to verify all branches')
    source = (DATA / manifest['base']).read_bytes()
    if hashlib.sha256(source).hexdigest() != manifest['base_sha256']:
        raise ValueError('Full-clear command record does not match the manifest')
    base = json.loads(source)
    for name in [args.branch] if args.branch else manifest['branches']:
        raw = restore(base, manifest['branches'][name])
        if args.output:
            with args.output.open('xb') as target:
                target.write(raw)
        print(name, len(raw), hashlib.sha256(raw).hexdigest())
