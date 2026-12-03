"""Resolve the original attack signal for each directional release of a sortie spell."""
import json
from pathlib import Path

import dxanim_lib as dx
from fx_export import ROOT, SOURCE
from functools import lru_cache

# Explicit file identities and poses already used to draw the actor in official sorties.
DATA = ROOT / "prototype/assets"
OUTPUT = ROOT / "prototype/data/sortie_sync.json"


@lru_cache(None)
def programs(filename):
    return dx.parse_program_blocks((SOURCE.parent / filename).read_bytes())


def build():
    skills = json.loads((ROOT / "prototype/data/skill_visuals.json").read_bytes())["rows"]
    jobs = json.loads((DATA / "school_personal_skills/catalog.json").read_bytes())["jobs"]
    spring = json.loads((DATA / "school_january_recovery/catalog.json").read_bytes())["jobs"]
    result = {}
    for path in sorted(DATA.glob("school_*/catalog.json")):
        document = json.loads(path.read_bytes())
        if not isinstance(document, dict):
            continue
        for skin in document.get("skins", {}).values():
            if "source" not in skin or "actions" not in skin:
                continue
            source = Path(skin["source"]["local_file"]).name.upper()
            extra = jobs.get(str(skin["job"]), {}).get("actions", {})
            for skill in (11, 20, 48, 59):
                poses = skin["actions"].get(f"{skill}_attack", extra.get(str(skills[skill]["release_action"]), {}))
                if skill == 48 and not poses:
                    poses = spring.get(str(skin["job"]), {})
                for pose in poses.values():
                    block, number = pose["block"], pose["animation"]
                    key = f"{source}/{block}/{number}"
                    if key in result:
                        continue
                    signal = dx.interpret_signals(programs(source), block, number)
                    attack = [e["tick"] for e in signal["events"] if e["flag"] == 4]
                    if attack:
                        result[key] = min(attack)
    return result


if __name__ == "__main__":
    OUTPUT.write_bytes((json.dumps(build(), sort_keys=True, separators=(",", ":"))+"\n").encode())
