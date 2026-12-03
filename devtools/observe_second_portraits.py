"""Collect unselected, single and group roster cells inside the qualified guest."""
from pathlib import Path
import struct
import sys
import time
from zipfile import ZIP_DEFLATED, ZipFile

from compare_sortie_native import ROOT, screenshot
from observe_second_strategies import observe


def capture(stage, label):
    assert stage.parent == ROOT and label.isalnum()
    run = stage / label
    run.mkdir()

    def exercise(game, report):
        for name in ("idle", "selected", "group"):
            if name == "selected":
                game.click((26, 56))
            if name == "group":
                left, top, width, height = struct.unpack("<4i", game.read(0x7A2970, 16))
                x, y = game.unit(0)["cell"]
                game.click((left + int((x+.5)*width/96), top + int((y+.5)*height/144)))
                time.sleep(.35)
                game.drag_party()
            time.sleep(.5)
            game.move((720, 400))
            time.sleep(.35)
            report[name] = [game.unit(i)["selected"] for i in range(3)]
            screenshot(run / (name + ".png"), (0, 30, 100, 171))

    observe(stage, run, exercise)
    with ZipFile(stage / (label + ".zip"), "x", ZIP_DEFLATED) as archive:
        for path in run.iterdir():
            archive.write(path, path.name)


if __name__ == "__main__":
    capture(Path(__file__).resolve().parent, sys.argv[1])
