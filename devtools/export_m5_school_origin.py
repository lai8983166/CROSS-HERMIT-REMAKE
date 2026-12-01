"""Rebuild both Godot cycle assets with python -B -m devtools.export_m5_school_origin.

school_cycle_origin.bin is a deterministic gzip of the 198356-byte 49E930 new-game
state plus the live 45 student records. NewGameSchoolEmulator initializes those
records from executable table 0x6F5088 and executes the original initializer.
Original image SHA-256: 588b4288e4c737dc489d2b9bc0652cca85e3d668b1784942ef4b4bda916f1005
Gzip SHA-256: 04f0cefdb9733decd5787b13d39524532e430f718d7e80861ef3527940c2d232

school_cycle_options.bin is a byte-for-byte copy of CROSS HERMIT/CROSS HERMIT/OPTION.BIN.
These ten 32-bit settings are serialized from the running game's settings mirror.
SHA-256: 37afcfb7c0eb51004162e9a6ca6b12b3f2efe0021061dfcd681ce049ea26950d
"""
import gzip
from pathlib import Path

from tools.new_game_school_emulation import CHAR, STATE, STATE_SIZE, STRIDE, NewGameSchoolEmulator


def build():
    cpu = NewGameSchoolEmulator()
    cpu.initialize()
    raw = bytearray(cpu.uc.mem_read(STATE, STATE_SIZE))
    start = 0x7BC6AC - STATE
    raw[start:start + 45 * STRIDE] = cpu.uc.mem_read(CHAR, 45 * STRIDE)
    return gzip.compress(raw, compresslevel=9, mtime=0)


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    out = root / "prototype/data"
    (out / "school_cycle_origin.bin").write_bytes(build())
    options = (root / "CROSS HERMIT/CROSS HERMIT/OPTION.BIN").read_bytes()
    if len(options) != 40:
        raise ValueError("expected ten 32-bit game options")
    (out / "school_cycle_options.bin").write_bytes(options)
