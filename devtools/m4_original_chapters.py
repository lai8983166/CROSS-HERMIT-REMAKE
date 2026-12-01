"""Execute the original ADV dispatcher on every Big5 chapter with headless presentation.

Default corpus replay uses the pinned 34-person December school save. Each case
starts at its named chapter. Grade/ending alternatives explicitly replace only
the inputs named in the case. No OS process, native renderer or save is modified.
"""
import argparse
import gzip
import hashlib
import json
import struct
from pathlib import Path

from unicorn import Uc, UcError, UC_ARCH_X86, UC_MODE_32, UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX, UC_X86_REG_ECX, UC_X86_REG_EIP, UC_X86_REG_ESP

from devtools.m4_chapter_inventory import CHAPTERS, inspect_chapter
from tools.tactics_exit_emulation import BASE, RETURN, ROOT, SOURCE, SOURCE_SHA256, STACK
from tools.scene5_script_emulation import VM

SAVE = ROOT / '.venv-audit/native-worker/m3-new-baseline/school-12-1.sav'
SAVE_SHA = 'e3769cdba268534ebd3a2f887566f5b9a52d8844bc131d5869d78a8d023ce348'
SCHOOL = 0x7A50E8
RESOURCES = 0x5000000
SLOT = 0x10000
DISPATCH = 0x4CE8F0
EFFECTS = {91, 144, 145, 151, 153}
PRESENTATION = {12, 13, 20, 21, 22, 24, 26, 27, 28, 29, 30, 31, 32, 33, 35, 36,
                40, 43, 44, 45, 46, 48, 50, 51, 56, 59, 63, 64, 65, 67, 69, 74, 153}
CHOICE_SEQUENCES = {'CHAPTER309': [[0], [1]], 'CHAPTER310': [[0], [1, 0], [1, 1], [1, 2]]}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def source_text(raw):
    # The original lookup uses the low 20 bits of each four-byte pool entry.
    pool, = struct.unpack_from('<I', raw, 12)
    if pool == len(raw):
        return []
    count, = struct.unpack_from('<I', raw, pool)
    strings = []
    for index in range(count):
        relative = struct.unpack_from('<I', raw, pool + 4 + index * 4)[0] & 0xfffff
        if not 4 + count * 4 <= relative < len(raw) - pool:
            raise ValueError('invalid text pointer')
        start = pool + relative
        value = raw[start:raw.index(0, start)]
        strings.append(value)
    return strings


class OriginalChapters:
    def __init__(self, save, expected_sha):
        self.save = save
        if len(save) != 198356 or digest(save) != expected_sha:
            raise ValueError('school save identity differs')
        image = SOURCE.read_bytes()
        if digest(image) != SOURCE_SHA256:
            raise ValueError('original code identity differs')
        self.data = {}
        self.addresses = {}
        self.names = {}
        self.text_pool = {}
        self.uc = Uc(UC_ARCH_X86, UC_MODE_32)
        self.uc.mem_map(BASE, (len(image) + 4095) & ~4095)
        self.uc.mem_write(BASE, image)
        self.uc.mem_map(STACK, SLOT)
        self.uc.mem_map(RETURN, 4096)
        sources = sorted(CHAPTERS.glob('CHAPTER*.YBC'))
        if len(sources) != 153:
            raise ValueError('incomplete original corpus')
        self.uc.mem_map(RESOURCES, len(sources) * SLOT)
        for index, p in enumerate(sources):
            b = p.read_bytes()
            if b != (CHAPTERS.parent / p.name).read_bytes() or len(b) >= SLOT:
                raise ValueError('Big5 resource or length differs')
            inspect_chapter(b)
            name = p.stem.upper()
            addr = RESOURCES + index * SLOT
            self.addresses[name] = addr
            self.names[addr] = name
            self.data[name] = b
            self.text_pool[name] = source_text(b)
            self.uc.mem_write(addr, b)
        self.image = image
        opmap = json.loads((ROOT / 'analysis/ybc32_opmap.json').read_text())
        self.presentation = {int(opmap[str(op)][0], 16): op for op in PRESENTATION}
        for addr in self.presentation:
            self.install(addr, self.presentation_call)
        # Pure resource and graphical/OS dependencies of the original handlers.
        self.adapters = {0x56CE80: ('stack_check', 0), 0x42B2D0: ('debug_print', 0),
                         0x4CD8D0: ('reset_presentation', 4), 0x428AD0: ('release', 0),
                         0x4500B0: ('resource_key', 4), 0x42ABC0: ('size', 0),
                         0x42AE20: ('bytes', 0), 0x4DB230: ('music_fade', 0),
                         0x4C7CD0: ('choices_clear', 0), 0x4C7F80: ('choice_label', 4),
                         0x41E500: ('audio_stop', 0), 0x4DB270: ('fade_ready', 0),
                         0x4DB120: ('fade_release', 0)}
        for addr in self.adapters:
            self.install(addr, self.adapter_call)
        self.install(0x4C2120, self.check_text_pointer)
        self.text_seen = None

    def install(self, address, callback):
        self.uc.hook_add(UC_HOOK_CODE, callback, begin=address, end=address)

    def read(self, address, fmt='I'):
        return struct.unpack('<' + fmt, self.uc.mem_read(address, struct.calcsize('<' + fmt)))[0]

    def write(self, address, value, fmt='I'):
        self.uc.mem_write(address, struct.pack('<' + fmt, value))

    def return_from(self, value, popped):
        sp = self.uc.reg_read(UC_X86_REG_ESP)
        self.uc.reg_write(UC_X86_REG_EAX, value)
        self.uc.reg_write(UC_X86_REG_ESP, sp + 4 + popped)
        self.uc.reg_write(UC_X86_REG_EIP, self.read(sp))

    def presentation_call(self, uc, address, size, context):
        # The real dispatcher already fetched the opcode. Ready presentation
        # returns wait state zero; it never sets the VM instruction pointer.
        self.return_from(0, 12)

    def check_text_pointer(self, uc, address, size, context):
        sp = uc.reg_read(UC_X86_REG_ESP)
        pool, index = self.read(sp + 4), self.read(sp + 8, 'H')
        pointer = pool + (self.read(pool + 4 + index * 4) & 0xfffff)
        source = self.text_pool[self.active][index]
        if bytes(uc.mem_read(pointer, len(source) + 1)) != source + bytes(1):
            raise ValueError('native TEXT/choice pointer differs from original resource')
        self.text_seen = index

    def adapter_call(self, uc, address, size, context):
        kind, pop = self.adapters[address]
        sp = uc.reg_read(UC_X86_REG_ESP)
        result = 0
        if kind == 'fade_ready':
            result = 1
        elif kind == 'stack_check':
            result = uc.reg_read(UC_X86_REG_EAX)
        elif kind == 'resource_key':
            result = self.read(sp + 4)
        elif kind in ('size', 'bytes'):
            ref = bytes(uc.mem_read(self.read(sp + 4), 128)).split(bytes(1))[0]
            parts = [p for p in ref.decode('ascii').upper().replace(chr(92), '/').split('/') if p]
            if parts[:-1] != ['DATA', 'ADV', 'DAT'] or not parts[-1].endswith('.YBC'):
                raise ValueError('unexpected native chapter load')
            target = parts[-1][:-4]
            result = len(self.data[target]) if kind == 'size' else self.addresses[target]
            if kind == 'bytes':
                self.chain.append(target)
        elif kind == 'choices_clear':
            self.labels = []
        elif kind == 'choice_label':
            self.labels.append(self.text_seen)
        self.return_from(result, pop)

    def call(self, address, *args):
        sp = STACK + 0xff00
        self.uc.mem_write(sp, struct.pack('<' + 'I' * (len(args) + 1), RETURN, *args))
        self.uc.reg_write(UC_X86_REG_ESP, sp)
        self.uc.reg_write(UC_X86_REG_ECX, VM)
        try:
            self.uc.emu_start(address, RETURN, count=2_000_000)
        except UcError as error:
            raise RuntimeError(f'{self.active} {self.at:#x} at x86 {self.uc.reg_read(UC_X86_REG_EIP):#x}') from error
        if (self.uc.reg_read(UC_X86_REG_EIP), self.uc.reg_read(UC_X86_REG_ESP)) != (RETURN, sp + 4 + len(args) * 4):
            raise RuntimeError('original function exceeded bounds or violated its stack convention')

    def reset(self, chapter, grade_overrides, ending):
        # Rebuild the writable image between routes, including initial native
        # character records reconstructed from their serialized mirrors.
        self.uc.mem_write(0x790000, self.image[0x390000:])
        self.uc.mem_write(SCHOOL, self.save)
        at = 0x7BC6AC - SCHOOL
        self.uc.mem_write(0x7E17E8, self.save[at:at + 65 * 0x4a0])
        self.uc.mem_write(VM, bytes(0x9400))
        self.write(0x7A4A00, 0)
        self.write(0x7E11A0, 0, 'h')  # This non-serialized field is a declared input.
        for key, value in grade_overrides.items():
            self.write(0x7A54CA + int(key), value, 'B')
        if ending is not None:
            for i in range(1, 12):
                self.write(0x7CF468 + i * 0x124, int(i == ending), 'i')
        self.active, self.at = chapter, 0
        self.chain = [chapter]
        self.write(VM + 0xc, self.addresses[chapter])
        self.write(VM + 5, 1, 'B')
        self.call(0x4CE560, 0, 7)
        self.write(VM + 0x92e1, 1, 'B')

    def school(self):
        def roster(address, count, cap):
            n = self.read(count, 'H')
            if n > cap:
                raise ValueError('native roster overflow')
            return list(struct.unpack('<' + 'H' * n, self.uc.mem_read(address, 2 * n)))
        return {'students': roster(0x7a5210, 0x7a5260, 40),
                'teachers': roster(0x7a5262, 0x7a528a, 20),
                'event_flag': self.read(0x7a55f6, 'h'), 'exit_flag': self.read(0x7e11a0, 'h'),
                'background': self.read(0x7a5292, 'h'),
                'availability': list(self.uc.mem_read(0x7a5120, 121)),
                'groups': [list(struct.unpack('<4h', self.uc.mem_read(0x7aaa22 + i * 28, 8))) for i in range(5)],
                'group_teachers': [self.read(0x7aaa12 + i * 28, 'h') for i in range(5)]}

    def run(self, chapter, choices=(), grade_overrides=None, ending=None):
        grades = grade_overrides or {}
        if chapter not in self.data:
            raise ValueError('unknown chapter')
        if any(key not in ('13', '29') or type(value) is not int or not 0 <= value <= 5
               for key, value in grades.items()):
            raise ValueError('unsupported mission-grade probe')
        if ending is not None and (type(ending) is not int or not 1 <= ending <= 11):
            raise ValueError('ending selector outside native 1..11 range')
        if any(type(index) is not int or index < 0 for index in choices):
            raise ValueError('invalid choice index')
        self.reset(chapter, grades, ending)
        inputs = {'choices': list(choices), 'mission_grades': grades,
                  'ending_selector': ending, 'save_sha256': digest(self.save),
                  'input_kind': 'controlled_fields_on_save' if grades or ending is not None else 'save_fields'}
        result = {'chapter': chapter, 'inputs': inputs, 'chain': self.chain, 'text': [],
                  'effects': [], 'menus': [], 'selectors': [], 'before': self.school()}
        menu = 0
        for _ in range(10000):
            self.active = self.names[self.read(VM + 0xc)]
            relative = self.read(VM + 0x1c)
            pointer = self.read(VM + 0x10) + relative
            self.at = pointer - self.addresses[self.active]
            op, size = struct.unpack_from('<HH', self.data[self.active], self.at)
            self.text_seen = None
            self.call(DISPATCH)
            if op == 17:
                expected = struct.unpack_from('<H', self.data[self.active], self.at + 4)[0]
                if self.text_seen != expected:
                    raise ValueError('native text handler did not resolve the expected original string')
                result['text'].append([self.active, expected])
            elif op in EFFECTS:
                raw = bytes(self.uc.mem_read(pointer + 4, size - 4))
                words = list(struct.unpack('<' + 'I' * (len(raw) // 4), raw))
                if any(w >> 28 != 2 for w in words):
                    raise ValueError('unexpected non-immediate effect')
                result['effects'].append([self.active, self.at, op, [w & 0xfffffff for w in words]])
            elif op in (169, 171):
                result['selectors'].append([self.active, self.at, op, self.read(VM + 0x3c)])
            elif op == 61:
                if menu >= len(choices) or not 0 <= choices[menu] < len(self.labels):
                    raise ValueError('unanswered native menu')
                result['menus'].append([self.active, self.at, self.labels, choices[menu]])
                self.call(0x4C1F40, 0, self.read(VM + 0x7820), self.read(VM + 0x7824), choices[menu])
                menu += 1
            elif op == 19:
                if self.read(VM + 4, 'B') or menu != len(choices):
                    raise ValueError('genuine native END or menu consumption missing')
                result['after'] = self.school()
                return result
            # Player answer above is explicit. Clear only its completed UI wait.
            if op == 61:
                self.write(VM + 0x20, 0, 'H')
            elif self.read(VM + 0x20, 'H') == 2 or (op == 151 and self.read(VM + 0x20, 'H')):
                self.call(DISPATCH)  # Original wait completion after replacement load.
            if self.read(VM + 0x20, 'H'):
                raise ValueError(f'unhandled native wait for opcode {op}')
        raise ValueError('chapter opcode budget exceeded')


def cases(engine):
    for chapter in engine.data:
        if chapter in CHOICE_SEQUENCES:
            for choices in CHOICE_SEQUENCES[chapter]:
                yield engine.run(chapter, choices)
        else:
            yield engine.run(chapter)
        if chapter in ('CHAPTER089', 'CHAPTER090', 'CHAPTER311'):
            mission = '13' if chapter == 'CHAPTER089' else '29'
            for grade in range(6):
                yield engine.run(chapter, grade_overrides={mission: grade})
        elif chapter == 'CHAPTER097':
            for selector in range(1, 12):
                yield engine.run(chapter, ending=selector)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--save', type=Path, default=SAVE)
    parser.add_argument('--save-sha256', default=SAVE_SHA)
    args = parser.parse_args()
    engine = OriginalChapters(args.save.read_bytes(), args.save_sha256)
    verified = list(cases(engine))
    report = {'schema': 1, 'image_sha256': SOURCE_SHA256,
              'source_sha256': {n: digest(b) for n, b in engine.data.items()},
              'raw_text_sha256': {n: [digest(s) for s in rows] for n, rows in engine.text_pool.items()},
              'presentation_adapters': sorted(PRESENTATION), 'cases': verified}
    data = json.dumps(report, ensure_ascii=False, separators=(',', ':')).encode()
    args.output.write_bytes(gzip.compress(data, mtime=0) if args.output.suffix == '.gz' else data)
    print(f'{len(engine.data)} original chapters, {len(verified)} paths, {len(data)} uncompressed bytes')


if __name__ == '__main__':
    main()
