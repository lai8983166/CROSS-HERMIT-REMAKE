"""Record a short MAP02 exchange as compressed binary changes, with per-read clocks."""
from concurrent.futures import ThreadPoolExecutor
from threading import Event
import json
import struct
import sys
import time
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

SLOTS = (0, 1, 2, 206, 207)
LATER = (0, 1, 2, 204, 205)
SIZE = 0x520 + 12
HEADER = struct.Struct("<4I")


def samples(archive):
    previous = 0
    with ZipFile(archive) as z, z.open("changes.bin") as stream:
        slots = tuple(json.loads(z.read("report.json"))["slots"])
        if slots not in (SLOTS, LATER):
            raise ValueError("Unexpected actor slots")
        while header := stream.read(HEADER.size):
            size = SIZE * len(slots)
            delta = stream.read(size)
            if len(delta) != size:
                raise ValueError("Truncated actor changes")
            previous ^= int.from_bytes(delta, "little")
            raw = previous.to_bytes(size, "little")
            rows = {slot: (raw[i*SIZE:i*SIZE+0x520], raw[i*SIZE+0x520:(i+1)*SIZE])
                    for i, slot in enumerate(slots)}
            yield (*HEADER.unpack(header), rows)


def capture(game, report, stream, confirm_strategy, later=False, press_at=None):
    from observe_second_chase import march
    if later:
        report["survey"] = []
    stop = Event()
    with ThreadPoolExecutor(max_workers=1) as pool:
        future = None

        def start():
            nonlocal future
            future = pool.submit(record, game, report, stream, stop, later)

        try:
            march(game, report, start, confirm_strategy, press_at)
            future.result()
        finally:
            stop.set()


def record(game, report, stream, stop, later):
    report["slots"] = LATER if later else SLOTS
    report["targets"] = []
    targets = {}
    previous_slots = {}
    previous = 0
    last = -1
    deadline = time.monotonic() + 100
    while not stop.is_set() and time.monotonic() < deadline:
        now = game.clock()
        if last == now:
            time.sleep(.001)
            continue
        last = now
        rng = game.read(game.ctrl + 0x2E70C, 8)
        base = game.ctrl + 0x80AEC
        enemy = game.read(base + 194*0x520, 56*0x520)
        data = bytearray()
        for slot in report["slots"]:
            j = (slot-194)*0x520
            data.extend(enemy[j:j+0x520] if slot >= 194 else game.read(base+slot*0x520, 0x520))
            data.extend(game.read(game.ctrl+0xD0C2C+176*slot+0x14, 12))
        modes = [game.read(game.ctrl+0xD0C2C+slot*176+0x9F, 1)[0] for slot in range(3)]
        if not report.get("modes") or report["modes"][-1][1] != modes:
            report.setdefault("modes", []).append([now, modes])
        through = game.clock()
        for slot in range(194, 250):
            j = (slot-194)*0x520
            if report.get("survey") is not None and 1450 <= now <= 2100:
                # Keep changes only. Record both read clocks, since an update
                # can be in progress when a direction or destination changes.
                state = [enemy[j+0x290], enemy[j+0x293], enemy[j+0x28A],
                         *enemy[j+0x4E7:j+0x4E9], *struct.unpack_from("<hh", enemy, j+0x4D0)]
                if previous_slots.get(slot) != state:
                    report["survey"].append([now, through, slot, *state])
                    previous_slots[slot] = state
            target = struct.unpack_from("<h", enemy, j+0x4EE)[0]
            if targets.get(slot) != target:
                report["targets"].append([now, slot, target, enemy[j+0x290], enemy[j+0x293]])
                targets[slot] = target
        current = int.from_bytes(data, "little")
        stream.write(struct.pack("<II", now, through) + rng)
        stream.write((current ^ previous).to_bytes(len(data), "little"))
        previous = current
        if now >= (2100 if later else 1550):
            return
    raise TimeoutError(last)


if __name__ == "__main__":
    from observe_second_strategies import ROOT, observe
    stage = Path(__file__).resolve().parent
    label = sys.argv[1]
    assert stage.parent == ROOT and label.isalnum()
    run = stage / label
    run.mkdir()
    with ZipFile(stage / (label+".zip"), "x", ZIP_DEFLATED) as z:
        try:
            with z.open("changes.bin", "w") as stream:
                # The timed case leaves strategy untouched and schedules only
                # the mouse press. Always use the observed request for replay.
                def exercise(game, report):
                    capture(game, report, stream, label.startswith("confirmed"),
                            label.endswith("Later"), 121 if label.startswith("timed") else None)
                observe(stage, run, exercise)
        finally:
            for path in run.iterdir():
                z.write(path, path.name)
