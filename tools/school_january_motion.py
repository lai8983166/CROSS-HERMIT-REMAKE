"""Export original terrain movement rates and actor search settings for both January dungeons."""
import json
import struct

from tools.school_formation_placement_catalog import source_catalog
from tools.tactics_exit_emulation import ROOT
from tools.tactics_exit_emulation import SOURCE
from tools.school_sortie_export import record_rules


def export():
    terrain = bytes.fromhex(source_catalog()['terrain_hex'])
    rows = [[struct.unpack_from('<i', terrain, base+12+16*mode)[0] for mode in range(4)]
            for base in range(0, len(terrain), 76)]
    path = ROOT/'prototype/data/school_january_movement.json'
    path.write_text(json.dumps(rows,separators=(',',':'))+'\n',encoding='utf8',newline='\n')
    image = SOURCE.read_bytes()
    write_search(image,range(37,41),"school_january_search.json")
    write_search(image,range(48,69),"school_january_abyss_search.json")


def write_search(image, scenes, filename):
    searches = {}
    for scene in scenes:
        entries = []
        for raw in record_rules(scene,image)['templates']:
            template = bytes.fromhex(raw)
            entries.append([struct.unpack_from('<i',template,0x20)[0],template[0x27],template[0x2f]])
        searches[str(scene)] = entries
    path = ROOT/'prototype/data'/filename
    path.write_text(json.dumps(searches,separators=(',',':'))+'\n',encoding='utf8',newline='\n')


if __name__ == '__main__':
    export()
