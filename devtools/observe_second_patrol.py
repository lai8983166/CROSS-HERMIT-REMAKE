"""Bounded MAP02 idle survey. Retain changes and a few full checkpoints."""
from pathlib import Path
import struct
import sys
import time
from zipfile import ZIP_DEFLATED, ZipFile

from observe_second_strategies import ROOT, observe


def sample(game, report):
    report["samples"] = []
    previous = {}
    milestones = [30, 80, 120, 300, 600, 900, 1000, 1600]
    stop = time.monotonic() + 60
    last = -1
    while time.monotonic() < stop:
        now = game.clock()
        if now == last:
            time.sleep(.001)
            continue
        last = now
        rng = struct.unpack("<II", game.read(game.ctrl + 0x2E70C, 8))
        raw = game.read(game.ctrl + 0x80AEC + 194 * 0x520, 46 * 0x520)
        through = game.clock()
        full = not previous or 30 <= now <= 80 or (milestones and now >= milestones[0])
        while milestones and now >= milestones[0]:
            milestones.pop(0)
        delta = {}
        for slot in range(194, 240):
            j = (slot - 194) * 0x520
            row = [raw[j+0x290], raw[j+0x293], raw[j+0x28A],
                   *struct.unpack_from("<ii", raw, j+0x2EC),
                   *struct.unpack_from("<hh", raw, j+0x4D0),
                   struct.unpack_from("<h", raw, j+0x2D4)[0]]
            key = row[:3] + row[5:7]
            if full or key != previous.get(slot):
                if slot == 207:
                    row.append(raw[j+0x290:j+0x2EC].hex())
                delta[slot] = row
            previous[slot] = key
        if delta or now <= 100:
            report["samples"].append([now, through, *rng, delta])
        if now >= 1600:
            return
    raise TimeoutError(last)


if __name__ == "__main__":
    stage = Path(__file__).resolve().parent
    label = sys.argv[1]
    assert stage.parent == ROOT and label.isalnum()
    run = stage / label
    run.mkdir()
    observe(stage, run, sample, early=True)
    with ZipFile(stage / (label + ".zip"), "x", ZIP_DEFLATED) as archive:
        archive.write(run / "report.json", "report.json")
