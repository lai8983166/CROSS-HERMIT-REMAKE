"""Bounded first contact on the same direct MAP02 march as observe_second_result."""
from pathlib import Path
import struct
import sys
import time
from zipfile import ZIP_DEFLATED, ZipFile

from observe_second_strategies import ROOT, observe


def chase(game, report):
    assert game.k.GetACP() == 950
    left, top, width, height = struct.unpack("<4i", game.read(0x7A2970, 16))

    def center(cell):
        x, y = cell
        game.click((left + int((x+.5)*width/96), top + int((y+.5)*height/144)))
        time.sleep(.32)

    center(game.unit(0)["cell"])
    game.drag_party()
    game.click((594, 667))
    center((32, 118))
    game.move(game.screen((1040, 1896)))
    time.sleep(.1)
    assert game.foreground()
    game.u.mouse_event(8, 0, 0, 0, 0)
    try:
        for _ in range(4000):
            if any(game.unit(i)["request"] == [1040, 1896] for i in range(3)):
                break
            time.sleep(.001)
        else:
            raise TimeoutError("No matching destination")
        report["order_clock"] = game.clock()
        time.sleep(.06)
    finally:
        game.u.mouse_event(16, 0, 0, 0, 0)
    game.move((720, 400))
    report["samples"] = []
    last = -1
    end = time.monotonic() + 95
    while time.monotonic() < end:
        now = game.clock()
        if now == last or now < 850:
            time.sleep(.001)
            continue
        last = now
        rng = struct.unpack("<II", game.read(game.ctrl + 0x2E70C, 8))
        rows = []
        for slot in (207, 1):
            raw = game.read(game.ctrl + 0x80AEC + slot*0x520, 0x520)
            record = struct.unpack_from("<I", raw, 0x258)[0]
            assert record == game.ctrl + 0xD0C2C + slot*176
            rows.append([raw.hex(), game.read(record, 176).hex()])
        report["samples"].append([now, game.clock(), *rng, rows])
        if now >= 1200:
            return
    raise TimeoutError(last)


if __name__ == "__main__":
    stage = Path(__file__).resolve().parent
    label = sys.argv[1]
    assert stage.parent == ROOT and label.isalnum()
    run = stage / label
    run.mkdir()
    observe(stage, run, chase)
    with ZipFile(stage / (label + ".zip"), "x", ZIP_DEFLATED) as archive:
        archive.write(run / "report.json", "report.json")
