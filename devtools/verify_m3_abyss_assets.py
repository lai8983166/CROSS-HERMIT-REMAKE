"""Authenticate every linked January abyss sprite, map atlas and scene manifest."""
import hashlib
import json

from tools.school_january_abyss import catalog
from tools.school_adventure_scene_rules import source_filenames
from tools.tactics_exit_emulation import ROOT, SOURCE


def main():
    project = ROOT/'prototype'
    manifest = json.loads((project/'data/school_january_48_floors.json').read_bytes())
    assert catalog() == json.loads((project/'data/school_january_abyss.json').read_bytes())
    assert list(map(int,manifest)) == list(range(48,69))
    image = SOURCE.read_bytes()
    assets = {}
    atlas_ids = set()
    for sid, row in manifest.items():
        n=int(sid)
        payload=(project/f'assets/school_january_{sid}/catalog.json').read_bytes()
        assert hashlib.sha256(payload).hexdigest()==row['sha256']
        data=json.loads(payload)
        scene=data['scenes'][sid]
        original, maps=source_filenames(image,n)
        source=(ROOT/'CROSS HERMIT/CROSS HERMIT/DATA/TACTICS/SCRIPT'/original).read_bytes()
        assert hashlib.sha256(source).hexdigest()==scene['script_sha256']==row['script_sha256']
        assert len(scene['actors'])==row['templates']
        if 'terrain_scene' in scene:
            assert scene['terrain_scene']==48+(n-48)%5
        else:
            assert scene['atlas'].split('/')[-1]==maps[0].lower().replace('.bin','.png')
            atlas_ids.add(scene['atlas'])
            assets[scene['atlas']]=scene['atlas_sha256']
        for skin in data['skins'].values():
            for frame in skin['frames'].values():
                key=frame['file']
                assert assets.setdefault(key,frame['file_sha256'])==frame['file_sha256']
    for key,digest in assets.items():
        assert key.startswith('res://') and hashlib.sha256((project/key[6:]).read_bytes()).hexdigest()==digest,key
    assert len(atlas_ids)==6
    print(f'21 scene catalogs, {len(assets)} linked files including {len(atlas_ids)} distinct terrain atlases verified.')


if __name__=='__main__':
    main()
