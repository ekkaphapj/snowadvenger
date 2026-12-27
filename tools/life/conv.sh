cd /home/claude/art; python3 beasts.py "$@" 2>&1 | grep -E "MADE|Error|line [0-9]+, in"
python3 - "$@" <<'P'
from PIL import Image; import sys,os,shutil
D='/home/claude/snowadvenger/assets/life/'
for n in sys.argv[1:]:
    for s in ('col','nor','glow'):
        f=f'/home/claude/art/out/{n}_{s}.png'
        if os.path.exists(f): Image.open(f).save(D+f'{n}_{s}.webp',quality=90,method=6)
    shutil.copy(f'/home/claude/art/out/{n}.glb',D)
P
