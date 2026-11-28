"""Source action 23 frames for January's Earth Harmony skill (55)."""
import json

from tools import school_sortie_export as sortie
from tools.school_year_job_skins import NAME, parent_frames
from tools.tactics_exit_emulation import ROOT, SOURCE, SOURCE_SHA256


def export(recovery=False):
    image = SOURCE.read_bytes()
    if sortie.digest(image) != SOURCE_SHA256:
        raise ValueError("Changed original executable")
    assets = ROOT / "prototype/assets"
    action_skill = 48 if recovery else 55
    out = assets / ("school_january_recovery" if recovery else "school_january_skills")
    out.mkdir(parents=True, exist_ok=True)
    jobs = json.loads((assets / NAME / "catalog.json").read_bytes())
    classes = json.loads((ROOT / "prototype/data/school_job_change.json").read_bytes())["classes"]
    personal = json.loads((assets / "school_personal_skills/catalog.json").read_bytes())
    data = {"jobs": {}, "frames": {}}
    for skill in ((33,48) if recovery else (55,75)):
        offset = 0x6C2DC8 - sortie.BASE + skill*72
        data[str(skill)] = image[offset:offset+72].hex()
    pose = image[0x611538-sortie.BASE+action_skill*16:0x611538-sortie.BASE+action_skill*16+3]
    if list(pose) != [12,23,15]:
        raise ValueError("Original earth spell pose")
    parents = parent_frames()
    for frame_map in [skin["frames"] for skin in jobs["skins"].values()] + list(personal["frames"].values()):
        for image_frame in frame_map.values():
            parents.setdefault(image_frame["file_sha256"], image_frame["file"])
    previous = sortie.PARENT_FRAMES
    try:
        sortie.PARENT_FRAMES = parents
        for key, base in jobs["skins"].items():
            job = base["job"]
            if action_skill not in classes[job-1]["skills"]:
                continue
            skins = {}
            actual = sortie.skin(base["character_id"],job,image,skins,out,[("23",23)])
            if actual != key:
                raise ValueError("Changed source palette")
            skin = skins[key]
            if data["jobs"].setdefault(str(job),skin["actions"]["23"]) != skin["actions"]["23"]:
                raise ValueError("Palette changed original action 23 timing")
            data["frames"][key] = {k:v for k,v in skin["frames"].items()
                                   if k not in base["frames"] and k not in personal["frames"].get(key,{})}
    finally:
        sortie.PARENT_FRAMES = previous
    destination = out / "catalog.json"
    destination.write_text(json.dumps(data,ensure_ascii=False,separators=(",",":"))+"\n",encoding="utf-8",newline="\n")
    print(sortie.digest(destination.read_bytes()))


if __name__ == "__main__":
    import argparse
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--recovery", action="store_true")
    export(cli.parse_args().recovery)