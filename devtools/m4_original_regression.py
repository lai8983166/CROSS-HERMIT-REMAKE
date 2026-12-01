"""Check the source-function witness against the earlier two live Chapter309 runs.

The other probes cover native eligibility gates, assigned class removal, tied
ending scores and controlled alternatives. They never enter a running game.
"""
from hashlib import sha256
import gzip
import json
import struct

from devtools.compare_native_chapter309 import compare as compare_live
from devtools.m4_original_chapters import OriginalChapters, ROOT, SAVE, SAVE_SHA


def require(condition, description):
    if not condition:
        raise ValueError(description)


def verify():
    raw = SAVE.read_bytes()
    engine = OriginalChapters(raw, SAVE_SHA)
    evidence = ROOT / 'analysis/m4-chapter309-paired.json.gz'
    with gzip.open(evidence, 'rt', encoding='utf8') as stream:
        live = json.load(stream)
    for choice, case in enumerate(live):
        summary = compare_live(raw, case['original'], case['remake'])
        route = engine.run('CHAPTER309', [choice])
        state = route['after']
        require(summary['choice'] == choice and state['students'] == case['original']['returned']['roster'][:34],
                'live role order differs')
        require(state['event_flag'] == summary['chapter_exit_flags']['0x7a55f6'] and
                state['exit_flag'] == summary['chapter_exit_flags']['0x7e11a0'], 'live exit flags differ')
        require(bytes(state['availability']).hex() == case['original']['returned']['availability'],
                'live duplicate-eligibility bits differ')
        line_ids = [index for _, index in route['text']]
        require(set(summary['sampled_text_indices']) <= set(line_ids) and
                line_ids == case['remake']['text_indices'], 'live sampled or reconstructed dialogue differs')
        require(route['before'] == state, 'duplicate join changed school')
    for chapter, key, identity in [('CHAPTER012', 'teachers', 117), ('CHAPTER081', 'students', 4)]:
        result = engine.run(chapter)
        before, after = result['before'], result['after']
        require(before['availability'][identity] == 0 and after['availability'][identity] == 1 and
                after[key] == before[key] + [identity], 'absent member did not join at roster tail')
    for chapter, identity in [('CHAPTER071', 2), ('CHAPTER076', 4), ('CHAPTER082', 3)]:
        result = engine.run(chapter)
        before, after = result['before'], result['after']
        require(after['students'] == [m for m in before['students'] if m != identity] and
                after['availability'][identity] == 0, 'departure or already-absent handling differs')
        require(after['groups'] == [[-1 if m == identity else m for m in group] for group in before['groups']],
                'vacated seat handling differs')
    # Feed only the specified score cells to the authentic selector; no selector register is preset.
    scores = bytearray(raw)
    for i in range(1, 13):
        value = 999 if i == 12 else (17 if i in (4, 9) else -1)
        struct.pack_into('<i', scores, 0x7CF468 - 0x7A50E8 + i * 0x124, value)
    controlled = OriginalChapters(bytes(scores), sha256(scores).hexdigest())
    result = controlled.run('CHAPTER097')
    require(result['selectors'][0][3] == 4 and result['chain'] == ['CHAPTER097', 'CHAPTER097D'],
            'ending max, first-tie, or playable selector domain differs')
    for invalid in ([], [2], [0, 1]):
        try:
            engine.run('CHAPTER309', invalid)
        except ValueError:
            continue
        raise AssertionError('invalid input accepted')
    print('Live 309 choices, native joins and removals, assigned seats, ending tie/range and invalid menus passed.')


if __name__ == '__main__':
    verify()
