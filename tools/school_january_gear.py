"""Export the original school inventory rows used by the January expedition."""
import hashlib
import json

from tools.tactics_exit_emulation import ROOT, SOURCE, SOURCE_SHA256


ITEM_IDS = (9,22,66,70,84,95,108)


ABYSS_ITEM_IDS = (3, 7, 8, 14, 19, 23, 33, 43, 44, 47, 48, 55, 56, 61, 80, 104, 111, 188)


def export():
    image=SOURCE.read_bytes()
    assert hashlib.sha256(image).hexdigest()==SOURCE_SHA256
    rows={str(n):image[0x2d5118+n*56:0x2d5118+(n+1)*56].hex() for n in ITEM_IDS}
    data={'items':rows,'slots':[image[0x2b2d88+j*64+4] for j in range(31)],
          'type_limits':list(image[0x2e45f8:0x2e45f8+20])}
    out=ROOT/'prototype/data/school_january_gear.json'
    out.write_text(json.dumps(data,separators=(',',':'))+'\n',encoding='ascii',newline='\n')
    print(hashlib.sha256(out.read_bytes()).hexdigest())
    # Only plain numeric modifiers represented by the battle projection.
    for name, item_ids, offsets in [
        ('abyss_gear', ABYSS_ITEM_IDS, (12,14,24,26,28,29,30,31,32)),
        ('abyss_weapons', (30,49,65,85,109), (12,14,33,34,36,38)),
    ]:
        extra = {}
        for item in item_ids:
            row = image[0x2d5118+item*56:0x2d5118+(item+1)*56]
            assert not any(row[k] for k in range(12,53) if k not in offsets)
            extra[str(item)] = row.hex()
        extra_out = ROOT/f'prototype/data/school_january_{name}.json'
        extra_out.write_text(json.dumps(extra,separators=(',',':'))+'\n',encoding='ascii',newline='\n')
        print(hashlib.sha256(extra_out.read_bytes()).hexdigest())


if __name__=='__main__':
    export()
