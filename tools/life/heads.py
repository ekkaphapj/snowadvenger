# Player heads: face textures without hair, and hairstyles as separate layers. All Rocketbox heads share one texture layout.
from PIL import Image
import numpy as np, os, glob, cv2, sys
RB='/home/claude/microsoft/microsoft-rocketbox/Assets/Avatars/'; OUT='/home/claude/art/out/'
FACES={'f':['Adults/Female_Adult_03','Professions/Sports_Female_02','Professions/Medical_Female_01','Adults/Female_Adult_12','Adults/Female_Adult_08'],
       'm':['Adults/Male_Adult_09','Adults/Male_Adult_10','Professions/Medical_Male_01','Adults/Male_Adult_20','Adults/Male_Adult_07']}
STYLES={'f':['Professions/Medical_Female_01','Professions/Medical_Female_03','Adults/Female_Adult_05','Adults/Female_Adult_03','Adults/Female_Adult_12','Adults/Female_Adult_08'],
        'm':['Adults/Male_Adult_07','Adults/Male_Adult_10','Adults/Male_Adult_02','Adults/Male_Adult_01','Adults/Male_Adult_09','Professions/Medical_Male_01']}
N=1024
def head(p): 
    f=glob.glob(RB+p+'/Textures/*head_color*')[0]; return cv2.resize(np.array(Image.open(f).convert('RGB'))[:,:,::-1],(N,N),interpolation=cv2.INTER_AREA)
yy,xx=np.mgrid[0:N,0:N]/N
# parts of the sheet: mouth and eye at the lower left; loose hair pieces at the lower right
EYE=((xx<.40)&(yy>.80))|((xx<.17)&(yy>.68))
def hairmask(im):
    g=im.astype(np.float32); lum=g@np.array([.114,.587,.299]); ref=np.median(lum[int(.42*N):int(.5*N),int(.40*N):int(.6*N)])
    sk=np.median(g[int(.42*N):int(.5*N),int(.40*N):int(.6*N)].reshape(-1,3),0)
    ratio=g/(lum[...,None]+1); d=np.abs(ratio-sk/(ref+1)).sum(2)
    h=((lum<ref*.60)|((lum<ref*.8)&(d>.16))).astype(np.uint8)
    h[(yy>.66)]=0
    inner=(((xx-.5)/.125)**2+((yy-.36)/.17)**2)<1
    # hair hangs together with the scalp; brows, eyes and lips do not
    h=cv2.morphologyEx(h,cv2.MORPH_OPEN,np.ones((3,3),np.uint8))
    seed=h.copy(); seed[inner&(yy>.20)&~((lum<ref*.42)&(yy<.30))]=0
    n,lab,st,_=cv2.connectedComponentsWithStats(seed,connectivity=8)
    keep=np.zeros(n,bool)
    for i in range(1,n): keep[i]=st[i,1]<.16*N and st[i,4]>400
    m=keep[lab].astype(np.uint8)*255
    m=cv2.morphologyEx(m,cv2.MORPH_CLOSE,np.ones((9,9),np.uint8))
    return m,sk,ref
def soft(m,r=5): return cv2.GaussianBlur(m.astype(np.float32)/255,(0,0),r)
if __name__=='__main__':
    sheets=[]
    for g in 'fm':
        base=head({'f':'Professions/Medical_Female_01','m':'Adults/Male_Adult_07'}[g]); bm,bsk,_=hairmask(base)
        bald=head('Adults/Male_Adult_14'); 
        for i,p in enumerate(FACES[g]):
            im=head(p); m,sk,_=hairmask(im)
            if g=='m' and p.endswith('_07'): pass
            # skin under the hair: the pulled-back reference head, matched to this complexion
            fill=np.clip(base.astype(np.float32)*(sk/bsk),0,255)
            need=cv2.dilate(m,np.ones((13,13),np.uint8)); a=soft(need,5)[...,None]
            out=im*(1-a)+fill*a
            # forehead and scalp above the hairline are plain skin with a dark scalp tone further up
            both=soft(cv2.bitwise_and(need,cv2.dilate(bm,np.ones((9,9),np.uint8))),7)[...,None]
            scalp=np.array(sk)*np.where(yy<.2,.52,.62)[...,None]
            out=out*(1-both)+scalp*both
            t=np.clip((.075-yy)/.02,0,1)[...,None]; out=out*(1-t)+scalp*t
            out[EYE]=im[EYE]
            out=np.clip(out,0,255).astype(np.uint8); s=cv2.resize(out,(512,512),interpolation=cv2.INTER_AREA)
            cv2.imwrite(f'{OUT}face_{g}{i}.png',s); sheets.append(s)
        for i,p in enumerate(STYLES[g]):
            im=head(p); m,sk,ref=hairmask(im)
            if g=='m': m[yy>.5]=0
            gray=cv2.cvtColor(im,cv2.COLOR_BGR2GRAY).astype(np.float32)
            def spread(q): # hair tone carried past its edge, so no skin shows at the border
                q=cv2.erode(q,np.ones((11,11),np.uint8)); q=np.where(cv2.GaussianBlur(gray,(0,0),3)>ref*.52,0,q).astype(np.float32)/255; r=gray*q
                num=np.zeros_like(r); den=np.zeros_like(r); out=None
                for k in (3,9,27,80):
                    w=cv2.GaussianBlur(q,(0,0),k)+1e-5; v=cv2.GaussianBlur(r,(0,0),k)/w
                    out=v if out is None else np.where(pw>.05,out,v); pw=w if k==3 else np.maximum(pw,w)
                return r+out*(1-q)
            gr=spread(m); gr=np.clip(gr/np.median(gr[m>0])*105,0,235)
            low=np.zeros((N,N),np.uint8)
            if g=='f' or p.endswith('_09'):
                low[(yy>.62)&(xx>.17)&~EYE&(gray<ref*.55)]=255
                q=low.copy(); q[gray<14]=0
                if (q>0).sum()>2000: g2=spread(q); low_g=np.clip(g2/np.median(g2[q>0])*100,45,235); gr=np.where(yy>.62,low_g,gr)
            a=np.maximum(soft(m,2.2),soft(low,1))
            s=np.dstack([gr,gr,gr,a*255]).clip(0,255).astype(np.uint8); s=cv2.resize(s,(512,512),interpolation=cv2.INTER_AREA)
            cv2.imwrite(f'{OUT}hair_{g}{i}.png',s)
            t=s[:,:,3:]/255.; sheets.append((s[:,:,:3]*t*np.array([.5,.7,.9])+np.array([200,60,200])*(1-t)).astype(np.uint8))
    k=11; rows=[np.hstack(sheets[r*k:(r+1)*k]) for r in range(2)]; cv2.imwrite('/tmp/a.jpg',cv2.resize(np.vstack(rows),None,fx=.36,fy=.36,interpolation=cv2.INTER_AREA))
