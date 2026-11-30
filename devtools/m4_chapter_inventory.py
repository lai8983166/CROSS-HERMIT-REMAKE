"""Inspect the instruction streams of the original Big5 ADV chapter corpus."""
from collections import Counter
from pathlib import Path
import struct


CHAPTERS = (Path(__file__).resolve().parents[1] / "CROSS HERMIT" / "CROSS HERMIT"
            / "DATA" / "ADV" / "DAT" / "BIG5")
JUMP_OPERAND = {8: 16, 11: 4}
SCRIPT_CALLS = {15, 172}


def inspect_chapter(data):
    if len(data) < 20:
        raise ValueError("truncated chapter header")
    tag, start, end, _, _ = struct.unpack_from("<5I", data)
    if tag != 4 or not 20 <= start < end <= len(data):
        raise ValueError("invalid chapter code bounds")
    cursor = start
    offsets = set()
    counts = Counter()
    jumps = []
    while cursor < end:
        if end - cursor < 4:
            raise ValueError(f"truncated instruction at {cursor:#x}")
        opcode, size = struct.unpack_from("<HH", data, cursor)
        if size < 4 or cursor + size > end:
            raise ValueError(f"invalid instruction size at {cursor:#x}")
        offsets.add(cursor - start)
        counts[opcode] += 1
        if opcode in JUMP_OPERAND:
            operand = JUMP_OPERAND[opcode]
            if operand + 4 > size:
                raise ValueError(f"truncated jump at {cursor:#x}")
            target, = struct.unpack_from("<I", data, cursor + operand)
            jumps.append((cursor - start, target))
        cursor += size
    if opcode != 19:
        raise ValueError("missing final CODE_END")
    for source, target in jumps:
        if target not in offsets:
            raise ValueError(f"jump {source:#x} targets invalid offset {target:#x}")
    return counts


def main():
    paths = sorted(CHAPTERS.glob("CHAPTER*.YBC"))
    if len(paths) != 153:
        raise SystemExit(f"expected 153 chapters, found {len(paths)}")
    totals = Counter()
    for path in paths:
        try:
            counts = inspect_chapter(path.read_bytes())
        except ValueError as error:
            raise SystemExit(f"{path.name}: {error}") from error
        totals.update(counts)
        if JUMP_OPERAND.keys() & counts.keys() or SCRIPT_CALLS & counts.keys():
            print(f"{path.stem}: IFGOTO={counts[8]} GOTO={counts[11]} "
                  f"SCRIPTEXEC={counts[15]} SCRIPT_LOAD={counts[172]}")
    print(f"{len(paths)} chapters, {sum(totals.values())} instructions, "
          f"{len(totals)} distinct opcodes, {totals[8] + totals[11]} checked jumps")


if __name__ == "__main__":
    main()
