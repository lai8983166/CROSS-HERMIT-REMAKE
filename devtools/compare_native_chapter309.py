"""Compare guest Godot output with sampled original Chapter309 runs and school reads."""
import argparse
import gzip
import hashlib
import json
from pathlib import Path
import struct


ROOT = Path(__file__).resolve().parents[1]
CHAPTER = ROOT / "CROSS HERMIT/CROSS HERMIT/DATA/ADV/DAT/CHAPTER309.YBC"
ORIGIN_SHA = "e3769cdba268534ebd3a2f887566f5b9a52d8844bc131d5869d78a8d023ce348"
STATE_BASE = 0x7A50E8
SCHOOL_RANGES = [(0x7a511c, 4), (0x7a5210, 82), (0x7a5120, 121), (0x7a528e, 4),
                 (0x7a55f6, 2), (0x7aaa12, 140), (0x7aacac, 720), (0x7cf34c, 18980)]


def require(condition, message):
    if not condition:
        raise ValueError(message)


def compare(raw, original, remake):
    choice = remake["choice"]
    require(choice in (0, 1) and remake["source"] == hashlib.sha256(raw).hexdigest() == ORIGIN_SHA,
            "unexpected source or choice")
    pinned, returned = original["pinned"], original["returned"]
    spans = []
    for address, length, digest, matched in pinned["matched_ranges"]:
        start = int(address, 16) - STATE_BASE
        require(matched and hashlib.sha256(raw[start:start+length]).hexdigest() == digest,
                "loaded school differs from the original save")
        spans.append((int(address, 16), length))
    require(spans == SCHOOL_RANGES, "incomplete loaded-school readback")
    roster = list(struct.unpack_from("<34h", raw, 0x128))
    require(struct.unpack_from("<h", raw, 0x178)[0] == 34 and
            pinned["roster"][:34] == remake["students"] == returned["roster"][:34] == roster and
            returned["state"]["students"] == 34, "student roster differs")
    require(remake["attempted_joins"] == ([20, 21] if choice == 0 else [19]), "join path differs")
    require(pinned["availability"] == returned["availability"] and
            all(bytes.fromhex(returned["availability"])[i] == 1 for i in (19, 20, 21)),
            "availability changed")
    rows = original["trace"]
    scene = [row for row in rows if row[5] == "CHAPTER309"]
    require(scene and all(row[1:3] == [31, [12, 1]] and row[4] == 34 for row in scene),
            "invalid chapter entry")
    require(len({row[12] for row in scene}) == 1, "sampled role, package, roster or item bytes changed")
    script = CHAPTER.read_bytes()
    require(hashlib.sha256(script).hexdigest() == "28c79ccc17179a99a230e9bfe111e75e854cfcfd822d745a30518d69f823a018",
            "unexpected original chapter")
    _, base, end, _, _ = struct.unpack_from("<5I", script)
    text_at_pc = {}
    pc = base
    while pc < end:
        opcode, size = struct.unpack_from("<HH", script, pc)
        if opcode == 17:
            text_at_pc[pc + size - base] = struct.unpack_from("<H", script, pc+4)[0]
        pc += size
    # The stored VM PC points past the last dispatched instruction.
    samples = [text_at_pc[row[7]] for row in scene if row[9] == 17 and row[7] in text_at_pc]
    expected = list(range(47)) + (list(range(49, 93)) if choice == 0 else list(range(93, 142)))
    require(remake["text_indices"] == expected and samples == sorted(samples)
            and set(samples) <= set(expected), "observed dialogue differs")
    require(any(row[9] == 61 for row in scene) and any(row[10] == choice and
            row[7] in text_at_pc and text_at_pc[row[7]] >= 49 for row in scene),
            "no matching choice readback")
    require(any(i >= 49 for i in samples), "no branch-specific text observed")
    end_pc = end - base - 4
    ends = [row for row in rows if row[0] >= scene[-1][0] and row[7] == end_pc and
            row[6] == 0 and row[9] == 19 and row[2] == [12, 1]]
    require(ends, "no sampled chapter exit")
    def flags(row):
        return {"0x7a55f6": row[3], "0x7e11a0": row[11]}
    require(flags(ends[0]) == remake["chapter_exit_flags"], "chapter exit flags differ")
    require(any(row[0] > ends[0][0] and row[5] == "CH001" and row[2] == [12, 2] and
                flags(row) == remake["workroom_flags"] for row in rows), "workroom flags differ")
    require(returned["state"]["date"] == remake["date"] == [12, 2] and
            remake["school_flags"] == {"0x7a55f6": returned["flag"], "0x7e11a0": returned["exit_flag"]} and
            any(row[5] == "CH002" and flags(row) == remake["school_flags"] for row in rows),
            "school return flags differ")
    return {"choice": choice, "sampled_text_indices": sorted(set(samples)),
            "chapter_candidate_digest": scene[0][12], "chapter_exit_flags": flags(ends[0]),
            "school_flags": remake["school_flags"], "students": len(roster)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("save", type=Path)
    parser.add_argument("evidence", type=Path)
    args = parser.parse_args()
    with gzip.open(args.evidence, "rt", encoding="utf-8") as stream:
        evidence = json.load(stream)
    require([case["remake"]["choice"] for case in evidence] == [0, 1], "missing choice")
    for case in evidence:
        print(json.dumps(compare(args.save.read_bytes(), case["original"], case["remake"])))
