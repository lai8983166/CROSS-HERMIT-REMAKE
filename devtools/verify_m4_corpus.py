"""Rebuild the native comparison on F: and replay every case through the Godot player."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

from devtools.m4_original_chapters import SAVE, SAVE_SHA, source_text
from devtools.m4_chapter_inventory import CHAPTERS

ROOT = Path(__file__).resolve().parents[1]
SAVED_REPORT = ROOT / "analysis/m4-corpus-acceptance.json"


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def validate(report):
    chapters = {p.stem: sha(p.read_bytes()) for p in CHAPTERS.glob("CHAPTER*.YBC")}
    if len(chapters) != 153 or chapters != report["source_sha256"]:
        raise ValueError("original chapter identities differ")
    catalog = json.loads((ROOT / "prototype/data/school_ybc_chapters.json").read_bytes())["chapters"]
    scene_bytes = {p.stem: source_text(p.read_bytes()) for p in CHAPTERS.glob("CHAPTER*.YBC")}
    for chapter, hashes in report["raw_text_sha256"].items():
        scene = catalog[chapter.removeprefix("CHAPTER")]
        if scene["sha256"] != chapters[chapter] or len(scene["texts"]) != len(hashes):
            raise ValueError(f"{chapter} source or text count differs")
        for i, (label, string_hash) in enumerate(zip(scene["texts"], hashes)):
            data = scene_bytes[chapter][i]
            if sha(data) != string_hash:
                raise ValueError(f"{chapter} text pointer {i} differs")
            data = data.replace(bytes.fromhex("8140"), bytes.fromhex("a140"))
            if (chapter, i) == ("CHAPTER023", 157):
                data = data[:-2] + bytes.fromhex("a143")
            elif (chapter, i) == ("CHAPTER042", 12):
                data = data.replace(bytes.fromhex("91e3"), "代".encode("cp950"))
            if label != data.decode("cp950"):
                raise ValueError(f"{chapter} visible text {i} differs")
    expected = Counter((name, (), (), None) for name in chapters)
    for name, choices in {"CHAPTER309": [(0,), (1,)], "CHAPTER310": [(0,), (1, 0), (1, 1), (1, 2)]}.items():
        del expected[name, (), (), None]
        for choice in choices:
            expected[name, choice, (), None] += 1
    for chapter, mission in [("CHAPTER089", "13"), ("CHAPTER090", "29"), ("CHAPTER311", "29")]:
        for grade in range(6):
            expected[chapter, (), ((mission, grade),), None] += 1
    for winner in range(1, 12):
        expected["CHAPTER097", (), (), winner] += 1
    actual = Counter()
    for case in report["cases"]:
        inputs = case["inputs"]
        actual[case["chapter"], tuple(inputs["choices"]), tuple(sorted(inputs["mission_grades"].items())), inputs["ending_selector"]] += 1
    if actual != expected:
        raise ValueError("missing, repeated or unexpected comparison path")


def run(godot, save):
    worker = ROOT / ".venv-audit/native-worker"
    with TemporaryDirectory(dir=worker, prefix="m4-verify-") as directory:
        tmp = Path(directory)
        path = tmp / "cases.json"
        subprocess.run([sys.executable, "-B", "-m", "devtools.m4_original_chapters", path,
                        "--save", save, "--save-sha256", SAVE_SHA], cwd=ROOT, check=True)
        raw = path.read_bytes()
        report = json.loads(raw)
        validate(report)
        subprocess.run([godot, "--headless", "--path", ROOT / "prototype", "--log-file", tmp / "godot.log",
                        "--script", ROOT / "devtools/verify_m4_chapters.gd", "--", save, path], check=True)
        subprocess.run([godot, "--headless", "--path", ROOT / "prototype", "--log-file", tmp / "school-ui.log",
                        "--script", ROOT / "devtools/verify_m4_chapter_library.gd", "--", save], check=True)
        cases = report["cases"]
        return {"schema": 1, "save_sha256": SAVE_SHA, "original_image_sha256": report["image_sha256"],
                "original_report_sha256": sha(raw), "chapters": len(report["source_sha256"]),
                "paths": len(cases), "input_kinds": dict(Counter(c["inputs"]["input_kind"] for c in cases)),
                "dialogue_rows": sum(len(c["text"]) for c in cases),
                "menu_decisions": sum(len(c["menus"]) for c in cases),
                "ordered_effects": sum(len(c["effects"]) for c in cases)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--save", type=Path, default=SAVE)
    parser.add_argument("--record", action="store_true", help="write acceptance summary after a successful replay")
    args = parser.parse_args()
    summary = run(args.godot.resolve(), args.save.resolve())
    if args.record:
        SAVED_REPORT.write_text(json.dumps(summary, indent=2) + "\n", encoding="utf8")
    elif summary != json.loads(SAVED_REPORT.read_bytes()):
        raise SystemExit("comparison passed but the recorded acceptance identities or counts differ")
    print(json.dumps(summary))
