"""Check the saved REA answers for the common field loop against the original PE."""
import argparse
import gzip
import hashlib
import json
from pathlib import Path

import pefile
from capstone import Cs, CS_ARCH_X86, CS_MODE_32

from devtools.rea_sortie_controls import IMAGE_SHA, ROOTS, TARGET
from tools.rea_wait_chain_review import need

SITES = """
453a0c 46b4fb 46b503 46b50b 46b57f 46b5b1 46f030 46f0aa 46fe4f 46fe87
46f3a2 46f66e 46f68b 46b7c4 46b7d0 48d859 48d8c0 48da5e 48da77 48da86
48da9c 48daa8 48d629 48d6ae 48cdbd 48ce36 48e34f 48e615 48e62d 48e641
48e655 48e67d 4708a4 4708ba 4708ce 4709f6 470a27 43d78e 43d7a9 4729cf
472904 472912 46d107 46d112 46d124
""".split()
DEFAULT = TARGET.parents[1] / ".venv-audit/native-worker/rea-sortie-controls-20261202/queries.jsonl.gz"


def review(source):
    pe = pefile.PE(str(TARGET), fast_load=True)
    base = pe.OPTIONAL_HEADER.ImageBase
    decode = Cs(CS_ARCH_X86, CS_MODE_32)
    need(hashlib.sha256(TARGET.read_bytes()).hexdigest() == IMAGE_SHA, "original image")
    with gzip.open(source, "rt", encoding="utf8") as f:
        rows = [json.loads(line) for line in f]
    need(rows[0][0] == "open_binary" and rows[-1][0] == "close_binary", "bounded session")
    listings, functions, refs = {}, {}, {}
    byte_count = 0
    for name, args, data in rows:
        if name in {"open_binary", "binary_session", "close_binary"}:
            continue
        need(data["subject"]["digest"]["sha256"] == IMAGE_SHA, "REA subject")
        expected_provider = "rea-workflow" if name == "binary_overview" else "ghidra"
        need(data["provider"]["id"] == expected_provider, "provider")
        value = data["normalized_result"]
        if name == "read_bytes":
            length = args["length"]
            va = int(args["address"], 16)
            need(value["complete"] and bytes.fromhex(value["bytes_hex"]) == pe.get_data(va-base, length),
                 "source bytes " + hex(va))
            byte_count += length
        if name == "procedure_assembly":
            lines = value.splitlines()
            functions[args["procedure"]] = len(lines)
            listings.update(dict(line.split(": ", 1) for line in lines))
        if name in {"xrefs", "procedure_callers"}:
            refs.setdefault(next(iter(args.values())), {})[name] = value
    need(set(functions) == {"0x" + a for a in ROOTS} and len(rows) == 41 and byte_count == 247,
         "complete battle queries")
    checked = {}
    for site in SITES:
        va = int(site, 16)
        i = next(decode.disasm(pe.get_data(va-base, 15), va))
        operands = listings[hex(va)].lower()
        need(operands.split()[0] == i.mnemonic, "instruction " + site)
        if i.mnemonic == "call":
            need(int(operands.split()[-1], 16) == int(i.op_str, 16), "call destination " + site)
        checked[hex(va)] = [i.bytes.hex(), i.mnemonic + " " + i.op_str, listings[hex(va)]]
    for site in (0x481e26, 0x49a551):
        i = next(decode.disasm(pe.get_data(site-base, 15), site))
        need((i.mnemonic, i.op_str) == ("call", "0x43d660"), "additional raw cross reference")
    return {"image_sha256": IMAGE_SHA, "calls": len(rows), "byte_count": byte_count,
            "functions": functions, "references": refs, "checked_sites": checked}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", nargs="?", type=Path, default=DEFAULT)
    args = parser.parse_args()
    print(json.dumps(review(args.source), indent=2))
