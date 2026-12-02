"""Compare the guest's two saved weeks and replay the live MAP01 facts in original code."""
import argparse
import hashlib
import json
import struct
import zipfile
from pathlib import Path

from devtools.player_april_frames import ORIGINAL, OriginalFiles, restore, seal
from devtools.verify_native_april_return import verify as native_return
from tools.school_year_played_week import CHAR_BASE, CHAR_STRIDE, FIELDS, PACKAGE_BASE, PACKAGE_STRIDE
from tools.school_august_four_lesson_check import relationship_address

ROOT = Path(__file__).resolve().parents[1]
BASE = 0x7A50E8
PARENT = ROOT / "analysis/original-new-game-baseline.json"
DEFAULT = ROOT / ".venv-audit/native-worker/player-april-route-20261202/proof.zip"
REPORT = ROOT / "analysis/player-april-route.json"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def saved_state(raw, award):
    def value(address, kind):
        return struct.unpack_from("<" + kind, raw, address - BASE)[0]

    roster = list(struct.unpack_from("<3h", raw, 0x128))
    members = {}
    for role in roster:
        package = PACKAGE_BASE + role * PACKAGE_STRIDE
        live = 0x7BC6AC + role * CHAR_STRIDE
        row = {"character_id": role, "growth_pools": [value(live + 16 + 8 * i, "i") for i in range(7)],
               "level_50": value(live + 0x50, "B"), "mvp_count": value(package + 0x120, "h"),
               "week_records": list(raw[package - BASE + 0x24:package - BASE + 0x24 + 177])}
        for key, base, stride, offset, step, count, kind in FIELDS:
            start = (0x7BC6AC if base == CHAR_BASE else base) + stride * role + offset
            row[key] = [value(start + step * i, kind) for i in range(count)]
        members[str(role)] = row
    people = roster + [value(0x7A5262, "h")]
    relationships = [{"from": a, "to": b, "value": value(relationship_address(a, b), "B")}
                     for a in people for b in people if a != b]
    return {"members": members, "last_result": award,
            "school": {"month": value(0x7A528E, "h"), "week": value(0x7A5290, "h"),
                       "student_ids": roster, "relationships": relationships},
            "item_flags": list(struct.unpack_from("<360H", raw, 0x7AACAC - BASE))}


def verify(bundle):
    parent = json.loads(PARENT.read_bytes())
    original = ROOT / parent["local_directory"]
    identities = {r["name"]: r["sha256"] for r in parent["files"]}
    prior = [(original / n).read_bytes() for n in ["prebattle.sav", "returned.sav"]]
    assert [digest(v) for v in prior] == [identities[n] for n in ["prebattle.sav", "returned.sav"]]
    with zipfile.ZipFile(bundle) as archive:
        new, resume, resume_first = [json.loads(archive.read(k + ".json")) for k in ["new", "resume", "resume-first"]]
        capture = json.loads(archive.read("capture.json"))
        assert capture["week1_reference"] == "prebattle.sav"
        first, second = prior[0], archive.read("week2.SAV")
        assert new["week1"]["sha256"] == digest(first) and len(first) == len(second) == len(prior[1]) == 198356
        processes = [new, resume, resume_first]
        assert len({r["pid"] for r in processes}) == 3 and all(r["renderer"]=="Windows" for r in processes)
        assert resume_first["next_mission"] == 1 and resume_first["resumed"] == {k:v for k,v in new["week1"].items() if k!="sha256"}
        assert new["pages"] == {"003": 153, "004": 16, "005": 9, "006": 141, "007": 43, "008": 73, "009": 13}
        assert new["orders"] == [[3, 15, 38], [4, 47, 38], [9, 31, 27]]
        assert new["week2"]["sha256"] == digest(second) and resume["next_mission"] == 2
        assert resume["resumed"] == {k: v for k, v in new["week2"].items() if k != "sha256"}
        env = json.loads(archive.read("run-environment.json"))
        assert env["original_saves"] == parent["preservation"]["preserved"]
        assert env["original_saves_sha256"] == parent["preservation"]["sha256"]
        assert env["options_sha256"] == parent["option_bin_sha256"]
        assert env["qualification_sha256"] == digest((bundle.parent / "qualification.json").read_bytes())
        for name, expected in env["scripts_lf_sha256"].items():
            path = ROOT / ("devtools/verify_player_april.gd" if name=="verify.gd" else "prototype/" + name)
            assert digest(path.read_bytes().replace(bytes([13,10]), bytes([10]))) == expected, name
        frames = {}
        originals = OriginalFiles()
        index = json.loads(archive.read("frame-index.json"))
        assert set(index) == {name + ".png" for name in [*ORIGINAL, "chapter-007", "chapter-008", "restart-next"]}
        for name, row in sorted(index.items()):
            frames[name] = digest(restore(archive, name, row, originals).tobytes())
        for name in ["new.log", "resume.log", "resume-first.log"]:
            log = archive.read(name)
            assert b"SVGA3D" in log and b"ERROR:" not in log
    state = saved_state(second, new["award"])
    replay = native_return(first, digest(first), {"score": new["score"], "facts": new["facts"], "state": state})
    assert sum(b if b < 128 else b - 256 for b in second[:44]+second[48:]) == struct.unpack_from("<i", second, 44)[0]
    checksum = set(range(44, 48))
    items = set(range(0x7AACAC-BASE, 0x7AACAC-BASE+720))
    skills = {0x7BC6AC-BASE + id*CHAR_STRIDE+0xB8+12*i for id in [3,4,9] for i in range(84)}
    differences = {i for i, (a,b) in enumerate(zip(second,prior[1])) if a != b}
    assert differences <= checksum | items | skills
    return {"parent_manifest_lf_sha256": digest(PARENT.read_bytes().replace(b"\r\n", b"\n")),
            "proof_file": bundle.relative_to(ROOT).as_posix(), "proof_bytes": bundle.stat().st_size,
            "proof_sha256": digest(bundle.read_bytes()), "guest_processes": [r["pid"] for r in processes],
            "capture": capture,
            "pages": new["pages"], "orders": new["orders"], "weeks": [new["week1"], new["week2"]],
            "first_save_identical_bytes": len(first), "returned_save_compared_bytes": len(second),
            "returned_different_bytes": {"checksum": len(differences & checksum), "item_flags": len(differences & items),
                                         "skill_status": len(differences & skills)},
            "original_code_replay": replay, "remake_terminal_clock": new["battle_clock"],
            "original_installation": {k:v for k,v in env.items() if k!="scripts_lf_sha256"}, "remake_rgb_sha256": frames}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--proof", type=Path, default=DEFAULT)
    parser.add_argument("--seal", type=Path, help="Seal a raw guest capture into a new --proof archive")
    parser.add_argument("--record", action="store_true")
    args = parser.parse_args()
    if args.seal:
        seal(args.seal.resolve(), args.proof.resolve())
    result = verify(args.proof.resolve())
    if args.record:
        REPORT.write_text(json.dumps(result, ensure_ascii=False, indent=2)+"\n", "utf8")
    elif result != json.loads(REPORT.read_bytes()):
        raise SystemExit("The proof differs from the recorded run.")
    print(json.dumps(result["original_code_replay"]))
