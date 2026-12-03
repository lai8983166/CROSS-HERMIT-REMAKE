"""Bounded first contact on the same direct MAP02 march as observe_second_result."""
from pathlib import Path
import struct
import sys
import time
from zipfile import ZIP_DEFLATED, ZipFile

from observe_second_strategies import ROOT, observe
from compare_sortie_native import screenshot


def march(game, report, on_selected=None, confirm_strategy=False, press_at=None):
    assert game.k.GetACP() == 950
    left, top, width, height = struct.unpack("<4i", game.read(0x7A2970, 16))

    def center(cell):
        x, y = cell
        game.click((left + int((x+.5)*width/96), top + int((y+.5)*height/144)))
        time.sleep(.32 if press_at is None else .18)

    center(game.unit(0)["cell"])
    game.drag_party()
    if on_selected is not None:
        on_selected()
    report["standby_before"] = game.clock()
    if press_at is None:
        game.click((594, 667))
    if confirm_strategy:
        # Hold the pointer over the released button until the game consumes it.
        for attempt in range(3):
            if attempt:
                game.click((594, 667))
            time.sleep(.45)
            modes = [game.read(game.ctrl+0xD0C2C+176*i+0x9F, 1)[0] for i in range(3)]
            if modes == [3, 3, 3]:
                break
        else:
            raise RuntimeError(f"Strategy was not accepted: {modes}")
    report["standby_after"] = game.clock()
    center((32, 118))
    game.move(game.screen((1040, 1896)))
    time.sleep(.1)
    assert game.foreground()
    if press_at is not None:
        deadline = time.monotonic() + 5
        while game.clock() < press_at and time.monotonic() < deadline:
            time.sleep(.001)
        if not game.foreground() or game.clock() < press_at:
            raise TimeoutError("Scheduled march")
    report["press_clock"] = game.clock()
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


def chase(game, report, crops=None):
    march(game, report)
    report["samples"] = []
    deadline = time.monotonic() + 70
    if crops:
        report["crops"] = []
        while game.clock() < 950 and time.monotonic() < deadline:
            time.sleep(.01)
        center(game.unit(1)["cell"])
        game.move((720, 400))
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
        if crops:
            enemy, archer = [bytes.fromhex(row[0]) for row in rows]
            if now >= 1190:
                # The first march also diverges after contact. Keep only
                # changes of target, action, cell or HP for the next exchange.
                actors = []
                for slot in (0, 1, 2, 206, 207):
                    raw = game.read(game.ctrl + 0x80AEC + slot*0x520, 0x520)
                    hp = struct.unpack("<h", game.read(game.ctrl + 0xD0C2C + slot*176 + 0x16, 2))[0]
                    actors.append([slot, *raw[0x4E7:0x4E9], struct.unpack_from("<h", raw, 0x4EE)[0],
                                   raw[0x290], raw[0x293], hp])
                events = report.setdefault("next", [])
                if not events or events[-1][-1] != actors:
                    events.append([now, game.clock(), *rng, actors])
            if enemy[0x290] == 6 and enemy[0x293] == 22:
                report.setdefault("attack", now)
            age = now - report.get("attack", now + 1)
            if age in (0, 24, 26, 30, 40, 54, 65, 74, 86, 92):
                x, y = game.screen(game.unit(1)["feet"])
                assert game.foreground() and 160 <= x <= 864 and 130 <= y <= 540
                screenshot(crops / f"hit-{age}.png", (x-160, y-100, 320, 160))
                screenshot(crops / f"bar-{age}.png", (0, 135, 50, 9))
                report["crops"].append([age, now, game.clock(), x, y,
                    *struct.unpack_from("<hh", archer, 16), *struct.unpack_from("<hh", enemy, 16)])
        else:
            report["samples"].append([now, game.clock(), *rng, rows])
        if now >= (1550 if crops else 1200):
            return
    raise TimeoutError(last)


if __name__ == "__main__":
    stage = Path(__file__).resolve().parent
    label = sys.argv[1]
    assert stage.parent == ROOT and label.isalnum()
    run = stage / label
    run.mkdir()
    observe(stage, run, lambda game, report: chase(game, report, run if label.startswith("view") else None))
    with ZipFile(stage / (label + ".zip"), "x", ZIP_DEFLATED) as archive:
        for path in run.iterdir():
            archive.write(path, path.name)
