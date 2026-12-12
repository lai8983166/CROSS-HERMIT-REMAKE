"""Read the unresolved fixed slots from the qualified original while the replay is active."""
from pathlib import Path
import hashlib
import json
import sys


def main():
    stage = Path(__file__).resolve().parent
    if stage!=Path('C:/ChaomofaWorker/MechanismReview6'):
        raise ValueError('dedicated guest required')
    sys.path.insert(0,str(stage.parent/'project'))
    from devtools.native_input_isolation import require_qualified_guest
    from compare_sortie_native import Game,GAME
    q = require_qualified_guest()
    exe = stage.parent/'project/.venv-audit/scene-callback-runtime/CROSS HERMIT/CROSS HERMIT/CROSS HERMIT.EXE'
    if hashlib.sha256(exe.read_bytes()).hexdigest()!=GAME:
        raise ValueError('image')
    g = Game(exe)
    slots = json.loads((stage/'fixed.json').read_bytes())
    if len(slots)!=65 or any(not 0x592000<=a<0x875900 or a%4 for a in slots):
        raise ValueError('unexpected fixed table')
    if not g.foreground():
        raise ValueError('original not active')
    result = dict(qualification=q['sha256'],pid=g.k.GetProcessId(g.handle),selector=g.selector(),
                  text=hashlib.sha256(g.read(0x401000,0x191000)).hexdigest(),
                  slots=[[a,g.word(a)] for a in slots])
    g.k.CloseHandle(g.handle)
    with (stage/'current.json').open('x') as fp:
        json.dump(result,fp)


if __name__=='__main__':
    main()
