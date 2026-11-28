"""Replay the pinned January inputs through the isolated original game's UI."""
import ctypes
from ctypes import wintypes
import hashlib
import json
from pathlib import Path
import sys
import time


def main():
    root = Path("C:/ChaomofaWorker")
    sys.path[:0] = [str(root), str(root / "project")]
    from devtools.native_input_isolation import require_qualified_guest
    from read_m3_guest_battle import observe
    import m3_order_control
    require_qualified_guest()
    pid = int(sys.argv[1])
    raw = (root / "m3-orders44.json").read_bytes()
    if hashlib.sha256(raw).hexdigest() != sys.argv[2]:
        raise ValueError("Unexpected order list")
    plan = json.loads(raw)
    sha = plan["departure_sha256"]
    if hashlib.sha256((root / "m3-export.sav").read_bytes()).hexdigest() != sha:
        raise ValueError("Original school export differs from the order list")
    game = root / "project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT/CROSS HERMIT.EXE"
    def snapshot():
        sample = observe(pid,44,game)
        if sample["date"] != [13,2]:
            raise ValueError("Unexpected original date")
        return sample
    def click_dialogue():
        user = ctypes.windll.user32
        user.SetProcessDPIAware()
        hwnd = user.GetForegroundWindow()
        owner = wintypes.DWORD()
        user.GetWindowThreadProcessId(hwnd,ctypes.byref(owner))
        if owner.value != pid:
            raise ValueError("Game lost guest focus")
        user.SetCursorPos(702,487)
        time.sleep(.08)
        user.mouse_event(2,0,0,0,0)
        try:
            time.sleep(.12)
        finally:
            user.mouse_event(4,0,0,0,0)
        time.sleep(.30)
    if snapshot()["elapsed"] != 0:
        raise ValueError("Expected original tactical clock zero")
    output = root / "m3-native44-inputs.jsonl"
    with output.open("x",encoding="utf8") as stream:
        for order in plan["orders"]:
            sequence = order["sequence"]
            row = {"sequence":sequence,"scheduled":2*order["remake_frame"]}
            try:
                s = snapshot()
                deadline = time.monotonic() + 20
                while 0 < s["elapsed"] < row["scheduled"] and time.monotonic() < deadline:
                    time.sleep(.015)
                    s = snapshot()
                row["before"] = s["elapsed"]
                if order["action"] == "opening":
                    click_dialogue()
                    row["dialogue_click"] = True
                    row["after"] = snapshot()["elapsed"]
                else:
                    cell = order.get("cell",[0,0])
                    argv = [pid,44,13,2,order["actor_slot"],order["actor_role"],*cell,sha]
                    if "target_slot" in order:
                        argv += ["--target-slot",order["target_slot"]]
                    if "spell" in order:
                        argv += ["--spell",order["spell"]]
                    sys.argv = ["m3_order_control",*map(str,argv)]
                    m3_order_control.main()
                    row["receipt"] = json.loads((root/"m3-move-receipt.json").read_bytes())
            except (ValueError,RuntimeError,OSError,StopIteration) as error:
                row["error"] = str(error) or type(error).__name__
            stream.write(json.dumps(row,separators=(",",":"))+"\n")
            stream.flush()


if __name__=="__main__":
    main()
