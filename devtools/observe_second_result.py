"""Observe MAP02's actual outcome after sending the three waiting students to the exit."""
from pathlib import Path
import struct
import sys
import time
import traceback
from zipfile import ZIP_DEFLATED, ZipFile

from compare_sortie_native import ROOT, screenshot
from observe_second_strategies import observe


def march(game, report, run):
    if game.k.GetACP() != 950:
        raise ValueError("expected Big5 guest")
    left, top, width, height = struct.unpack("<4i", game.read(0x7A2970, 16))

    def center(cell):
        x, y = cell
        game.click((left + int((x + .5) * width / 96), top + int((y + .5) * height / 144)))
        time.sleep(.32)

    center(game.unit(0)["cell"])
    game.drag_party()
    game.click((594, 667))
    center((32, 118))
    game.click(game.screen((32 * 32 + 16, 118 * 16 + 8)), True)
    game.move((720, 400))
    last, stalled = -1, 0
    deadline = time.monotonic() + 170
    while time.monotonic() < deadline and game.selector() == 16:
        now = game.clock()
        rows = [game.unit(i) for i in range(3)]
        report["observations"].append([now, [u["cell"] for u in rows], [u["action"] for u in rows]])
        stalled = stalled + 1 if now == last else 0
        if stalled:
            if stalled == 2 and not (run / "first-stop.png").exists():
                screenshot(run / "first-stop.png", (0, 0, 1024, 768))
            game.click((702, 487) if stalled % 2 == 0 else (510, 336))
        last = now
        time.sleep(1)
    if game.selector() != 11:
        raise RuntimeError("MAP02 did not enter its results screen")
    time.sleep(2)
    screenshot(run / "results.png", (0, 0, 1024, 768))


if __name__ == "__main__":
    stage = Path(sys.argv[1]).resolve()
    label = sys.argv[2]
    if stage.parent != ROOT or not label.isalnum():
        raise ValueError("expected a fresh label under the isolated guest stage")
    run = stage / label
    run.mkdir()
    try:
        observe(stage, run, lambda game, report: march(game, report, run))
    except Exception:
        (run / "error.txt").write_text(traceback.format_exc(), encoding="utf8")
        raise
    finally:
        with ZipFile(stage / (label + ".zip"), "x", ZIP_DEFLATED) as archive:
            for path in run.iterdir():
                archive.write(path, path.name)
