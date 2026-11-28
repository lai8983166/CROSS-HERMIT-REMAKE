"""Export original battle poses for January warriors using skill 2."""
import json

from tools import school_sortie_export as sortie
from tools.school_year_job_skins import NAME, parent_frames
from tools.tactics_exit_emulation import ROOT, SOURCE, SOURCE_SHA256


def export():
    image=SOURCE.read_bytes()
    assert sortie.digest(image)==SOURCE_SHA256
    assets=ROOT/'prototype/assets'
    out=assets/'school_january_strike'
    out.mkdir(exist_ok=True)
    jobs=json.loads((assets/NAME/'catalog.json').read_bytes())
    personal=json.loads((assets/'school_personal_skills/catalog.json').read_bytes())
    classes=json.loads((ROOT/'prototype/data/school_job_change.json').read_bytes())['classes']
    offset=0x6C2DC8-sortie.BASE+2*72
    poses=image[0x611538-sortie.BASE+32:0x611538-sortie.BASE+35]
    assert list(poses)==[11,30,14]
    data={'row':image[offset:offset+72].hex(),'actions':[],'action_index':{},'frames':{}}
    parents=parent_frames()
    for mapping in [skin['frames'] for skin in jobs['skins'].values()]+list(personal['frames'].values()):
        for entry in mapping.values():
            parents.setdefault(entry['file_sha256'],entry['file'])
    previous=sortie.PARENT_FRAMES
    try:
        sortie.PARENT_FRAMES=parents
        for key,base in jobs['skins'].items():
            if 2 not in classes[base['job']-1]['skills']:
                continue
            skins={}
            actual=sortie.skin(base['character_id'],base['job'],image,skins,out,
                               [(str(p),p) for p in poses])
            assert actual==key
            actions=skins[key]['actions']
            if actions not in data['actions']:
                data['actions'].append(actions)
            data['action_index'][key]=data['actions'].index(actions)
            data['frames'][key]={k:v for k,v in skins[key]['frames'].items()
                                 if k not in base['frames'] and k not in personal['frames'].get(key,{})}
    finally:
        sortie.PARENT_FRAMES=previous
    destination=out/'catalog.json'
    destination.write_text(json.dumps(data,ensure_ascii=False,separators=(',',':'))+'\n',encoding='utf8',newline='\n')
    print(sortie.digest(destination.read_bytes()))


if __name__=='__main__':
    export()
