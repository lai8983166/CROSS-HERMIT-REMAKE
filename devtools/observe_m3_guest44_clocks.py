"""Capture remaining January checkpoints independently when an earlier clock was missed."""
import hashlib
import json
from pathlib import Path
import sys


def main():
    root=Path("C:/ChaomofaWorker")
    sys.path[:0]=[str(root),str(root/"project")]
    from devtools.native_input_isolation import require_qualified_guest
    from read_m3_guest_battle import observe
    require_qualified_guest()
    pid=int(sys.argv[1])
    sha=sys.argv[2]
    if hashlib.sha256((root/"m3-export.sav").read_bytes()).hexdigest()!=sha:
        raise ValueError("Incorrect January school source")
    game=root/"project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT/CROSS HERMIT.EXE"
    times=list(map(int,sys.argv[3:]))
    if not times or times!=sorted(set(times)):
        raise ValueError("Expected chronological clocks")
    with (root/"m3-native44-remaining.jsonl").open("x") as captures, (root/"m3-native44-missed.jsonl").open("x") as missed:
        for clock in times:
            try:
                s=observe(pid,44,game,at_clock=clock)
                if s["date"]!=[13,2]:raise ValueError("Unexpected original date")
                s["units"]=[u for u in s["units"] if u["slot"]<19]
                s["exported_school_sha256"]=sha
                captures.write(json.dumps(s,separators=(",",":"))+"\n")
                captures.flush()
            except (ValueError,RuntimeError,OSError) as exc:
                missed.write(json.dumps({"clock":clock,"error":str(exc)})+"\n")
                missed.flush()


if __name__=="__main__":
    main()
