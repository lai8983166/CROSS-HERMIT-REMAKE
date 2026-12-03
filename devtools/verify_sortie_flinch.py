"""Digest original draw submissions and indexed student pixels for both flinch choices."""
import hashlib
import json
import struct
import sys

from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EIP, UC_X86_REG_ESP

from verify_sortie_recovery_poses import ROOT, EXE, EXE_SHA256, SLOTS, AttachedEffectClock, checked_bytes, dx

sys.path.insert(0, str(ROOT))
from tools.school_first_unit_animation_catalog import normalize_palette


def verify(image, skin, digest):
    data = checked_bytes(ROOT / skin["source"]["local_file"], skin["source"]["sha256"])
    offsets = dx.parse_dxanim(data)
    frames = dx.parse_container(data, offsets[6])[2]
    palettes = dx.parse_container(data, offsets[7])[2]
    external = offsets[7] + palettes[skin["palette_variant"]-1]
    pixels = {}
    machine = AttachedEffectClock(image, data, offsets)
    cpu = machine.cpu
    job = skin["job"]
    group = struct.unpack_from("<h", image, 0x210538 + job * 8 + 4)[0] + 8
    for offset, table in ((0x4C, 0x20E850), (0x50, 0x20F070)):
        cpu.mem_write(machine.ASSET + offset, image[table + 4*group:table + 4*group + 4])
    recovery = image[0x211538 + (100+job)*16 + 2]
    draws = []
    frame = None

    def capture(mu, address, _size, _context):
        nonlocal frame
        stack = mu.reg_read(UC_X86_REG_ESP)
        ret, a, b = struct.unpack("<Iii", mu.mem_read(stack, 12))
        if address == 0x407870:
            frame = b
        else:
            draws.append((frame, a, b))
        mu.reg_write(UC_X86_REG_ESP, stack + 12)
        mu.reg_write(UC_X86_REG_EIP, ret)

    for address in (0x407870, 0x4079C0):
        cpu.hook_add(UC_HOOK_CODE, capture, begin=address, end=address)
    for action in (8, 9):
        for direction in sorted(SLOTS):
            machine.call(0x409EF0, machine.OWNER)
            cpu.mem_write(machine.OWNER + 0x1C, struct.pack("<I", machine.ASSET))
            for age in range(62):
                if age in (0, 46, 60):
                    machine.call(0x465040, machine.OWNER, {0:action,46:recovery,60:2}[age], direction)
                machine.call(0x40A100, machine.OWNER)
                machine.call(0x40A1E0)
                machine.call(0x40A220, machine.OWNER)
                draws.clear()
                machine.call(0x40A290, machine.ASSET + 0x3000, 0, 0, 2, 3, 1)
                (index, x, y), = draws
                if index not in pixels:
                    at = offsets[6] + frames[index]
                    indices = dx.decode_bmp(data, at)[2]
                    start = at+54 if data[offsets[8]+index] else external
                    palette = normalize_palette(data[start:start+1024])
                    rgba = b"".join(palette[i*4:i*4+3][::-1]+bytes([255 if i else 0]) for i in indices)
                    pixels[index] = hashlib.sha256(rgba).hexdigest()
                digest.update(f"{job},{action},{direction},{age},{index},{x},{y},{pixels[index]}\n".encode())
    print(job, recovery, len(pixels))


if __name__ == "__main__":
    image = checked_bytes(EXE, EXE_SHA256)
    catalog = json.loads((ROOT / "prototype/assets/school_one/catalog.json").read_bytes())
    digest = hashlib.sha256()
    for role in ("3", "4", "9"):
        verify(image, catalog["skins"][catalog["scenes"]["1"]["player_skins"][role]], digest)
    print(digest.hexdigest())
