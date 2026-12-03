"""Read renderable frames of attached sortie effects using the original x86 updates."""
import struct
from typing import NamedTuple

from unicorn import Uc, UC_ARCH_X86, UC_MODE_32
from unicorn.x86_const import UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

import dxanim_lib as dx


class EffectNode(NamedTuple):
    pc: int
    remaining: int
    repeats: int
    x: int
    y: int
    priority: int
    displayed: int
    flags: int
    depth: int
    finished: int


class AttachedEffectClock:
    """Run the original DxAnim update on one isolated, owned unit-effect slot."""

    ASSET = 0x11000000
    OWNER = ASSET + 0x100
    STACK = ASSET + 0x1F000
    ARCHIVE = 0x12000000
    RETURN = 0x110001F0
    POOL = 0x765728

    def __init__(self, image, data, offsets):
        self.cpu = Uc(UC_ARCH_X86, UC_MODE_32)
        self.cpu.mem_map(0x400000, (len(image) + 4095) & ~4095)
        self.cpu.mem_write(0x400000, image)
        self.cpu.mem_map(self.ASSET, 0x20000)
        size = offsets[6]  # Bitmap pixels are never accessed by the update.
        self.cpu.mem_map(self.ARCHIVE, (size + 4095) & ~4095)
        self.cpu.mem_write(self.ARCHIVE, data[:size])
        # Asset +4..+14 are the four program blocks and their descriptor table.
        # The texture-position object at +18 stores block 5's data pointer at +1C.
        self.cpu.mem_write(self.ASSET, struct.pack("<6I", self.ARCHIVE,
                           *(self.ARCHIVE + offset for offset in offsets[:5])))
        self.cpu.mem_write(self.ASSET + 0x1C, struct.pack("<I", self.ARCHIVE + offsets[5]))
        # 40D390 receives a silent sound device. Opcode 2 still executes.
        self.cpu.mem_write(0x7A49FC, struct.pack("<I", self.ASSET + 0x200))
        self.descriptors = dx.parse_block4_descriptors(data, offsets)
        self.opcodes = {}

    def call(self, address, *args):
        stack = self.STACK - 4 * (len(args) + 1)
        self.cpu.mem_write(stack, struct.pack("<" + "I" * (len(args) + 1), self.RETURN, *args))
        self.cpu.reg_write(UC_X86_REG_ESP, stack)
        self.cpu.reg_write(UC_X86_REG_ECX, self.ASSET)
        self.cpu.emu_start(address, self.RETURN, count=500000)
        if self.cpu.reg_read(UC_X86_REG_EIP) != self.RETURN or self.cpu.reg_read(UC_X86_REG_ESP) != self.STACK:
            raise ValueError(f"EFCT routine {address:x} did not return normally")

    def nodes(self):
        address, = struct.unpack("<I", self.cpu.mem_read(self.OWNER + 0x20, 4))
        rows = []
        while address:
            if len(rows) >= 2048 or not self.POOL <= address < self.POOL + 2048 * 88:
                raise ValueError("invalid original EFCT work list")
            work = self.cpu.mem_read(address, 88)
            # Omit pool addresses and mutable link pointers from the cycle key.
            pc, = struct.unpack_from("<I", work, 4)
            wait, repeat, x, y = struct.unpack_from("<hhhh", work, 14)
            order, = struct.unpack_from("<i", work, 24)
            displayed, = struct.unpack_from("<I", work, 40)
            rows.append(EffectNode(pc, wait, repeat, x, y, order, displayed, work[3], work[8], work[11]))
            address, = struct.unpack_from("<I", work, 32)
        return tuple(rows)

    def visible(self, nodes):
        # 40B890 exchange-sorts the newest-first link list. 40A290 traverses it
        # backwards and 40DF20 prepends each draw command to its depth bucket.
        ordered = list(enumerate(nodes))
        for i in range(len(ordered)):
            for j in range(i + 1, len(ordered)):
                if ordered[j][1].priority < ordered[i][1].priority:
                    ordered[i], ordered[j] = ordered[j], ordered[i]
        layers = []
        for index, node in ordered:
            if not node.displayed:
                continue
            if node.displayed not in self.opcodes:
                raw = self.cpu.mem_read(node.displayed, 10)
                self.opcodes[node.displayed] = dx.parse_instruction(bytes(raw))
            submitted = dx.resolve_visible_instruction(
                self.opcodes[node.displayed], self.descriptors, x=node.x, y=node.y,
                mirror_flags=node.flags & 3,
            )
            for layer in reversed(submitted):
                layer["work"] = index
                layers.append(layer)
        return layers

    def timeline(self, effect):
        self.cpu.mem_write(self.POOL, bytes(88 * 2048))
        self.call(0x409EF0, self.OWNER)
        # 465140 reads the global effect row. 40AF40 attaches it and performs
        # its first update immediately. An opcode-1 descendant shares OWNER.
        self.call(0x465140, self.OWNER, self.ASSET, effect, 0, 0, 7)
        ticks, seen = [], {}
        for tick in range(10000):
            nodes = self.nodes()
            if not nodes or nodes in seen:
                loop_tick = seen.get(nodes)
                break
            seen[nodes] = tick
            ticks.append((self.visible(nodes), [node.priority for node in nodes]))
            self.call(0x40A100, self.OWNER)
        else:
            raise ValueError(f"effect {effect} exceeded its clock budget")
        steps = []
        loop_from = None
        for tick, (layers, work) in enumerate(ticks):
            if tick == loop_tick:
                loop_from = len(steps)
            if steps and tick != loop_tick and (layers, work) == (steps[-1]["layers"], steps[-1]["work"]):
                steps[-1]["duration_ticks"] += 1
            else:
                steps.append(dict(duration_ticks=1, layers=layers, work=work))
        return dict(steps=steps, loop_from=loop_from, duration_ticks=len(ticks))
