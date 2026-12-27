# Copies the finished models and textures into the game.
from PIL import Image; import glob,os,shutil
S='/home/claude/art/out/'; D='/home/claude/snowadvenger/assets/life/'
for f in glob.glob(S+'*.png'):
    n=os.path.basename(f)[:-4]
    if n.startswith(('face_','hair_','cards_','suit_')) or n.endswith('_tex'): Image.open(f).save(D+n+'.webp',quality=86,method=6,alpha_quality=80)
for n in ['anchalee','mai','nida','dech','somchai','win','kanya','praew','boon','korn','suit_m','suit_f']+[f'head_{g}{i}' for g in 'mf' for i in range(6)]: shutil.copy(S+n+'.glb',D)
