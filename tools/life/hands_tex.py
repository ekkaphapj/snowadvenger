"""Pictures for the guns and gloves, made small enough for a phone. Usage: hands_tex.py <source assets dir> <out dir>"""
import sys
from PIL import Image
S,O=sys.argv[1],sys.argv[2]; op=lambda f: Image.open(f'{S}/{f}.png').convert('RGB')
def put(im,n,size,q): im.resize((size,size),Image.LANCZOS).save(f'{O}/{n}.webp',quality=q,method=6)
SETS={'pistol':'weapons/pistol/pistol','shotgun':'weapons/m870/m870','carbine':'weapons/m4/m4','knife':'weapons/knife/knife','arms':'characters/arms/arms'}
for n,f in SETS.items():
    k='' if n=='arms' else 'gun_'; b=512 if n=='knife' else 1024
    put(op(f+'_albedo'),k+n+'_col',b,84); put(op(f+'_normal'),k+n+'_nor',512,82); put(op(f+'_orm'),k+n+'_orm',512,78)
for t,size,q in (('albedo',1024,84),('normal',512,82),('orm',512,78)):   # the rifle and its telescope on one sheet: v from the bottom, as in hands.py
    c={'albedo':(18,24,34),'normal':(128,128,255),'orm':(255,30,40)}[t]; im=Image.new('RGB',(2048,2048),c)
    im.paste(op('weapons/m40/m40_'+t).resize((2048,1536),Image.LANCZOS),(0,0)); im.paste(op('weapons/m40/m40_scope_'+t).resize((1024,512),Image.LANCZOS),(0,1536)); put(im,'gun_rifle_'+{'albedo':'col','normal':'nor','orm':'orm'}[t],size,q)
# muzzle flash: four frames seen from behind the gun, four from the side
f=Image.open(f'{S}/textures/effects/muzzle_flash_8x8.png'); print(f.size,f.mode); w=f.size[0]//8; at=Image.new('L',(1024,512))
g=f.convert('L') if f.mode!='RGBA' else Image.composite(f.convert('L'),Image.new('L',f.size),f.split()[3])
for i in range(4): at.paste(g.crop((i*w,4*w,i*w+w,5*w)).resize((256,256),Image.LANCZOS),(i*256,0)); at.paste(g.crop((i*w,5*w,i*w+w,6*w)).resize((256,256),Image.LANCZOS),(i*256,256))
at.convert('RGB').save(f'{O}/muzzle.webp',quality=86,method=6)
