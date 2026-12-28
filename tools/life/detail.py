"""assets/life/detail.webp: fine surface relief used by scripts/finish.gdshader. R wood grain (along u), G woven cloth, B leather and orange-peel."""
import numpy as np
from PIL import Image
N=1024; OUT='/home/claude/snowadvenger/assets/life/detail.webp'
fx=np.fft.fftfreq(N)*N; X,Y=np.meshgrid(fx,fx); K=np.hypot(X,Y)
def nz(flt,sd,c=.2):
    g=np.real(np.fft.ifft2(np.fft.fft2(np.random.RandomState(sd).randn(N,N))*flt)); return (g-g.mean())/g.std()
def u(g,c=.19): return np.clip(.5+g*c,0,1)
v,uu=np.mgrid[0:N,0:N]/N
# wood: rings warped slowly, pores drawn out along the grain
warp=nz(np.exp(-((X/2.2)**2+(Y/4)**2)),1)
rings=np.sin(2*np.pi*(9*v+.55*warp)); rings=np.sign(rings)*np.abs(rings)**.7
pores=nz(np.exp(-(X/9)**2-((np.abs(Y)-150)/110)**2),2); fib=nz(np.exp(-(X/5)**2-((np.abs(Y)-45)/35)**2),3)
wood=u(rings*.75+fib*.8+pores*.7,.2)
# cloth: over-under weave with slightly uneven threads
T=64; a=np.sin(np.pi*uu*T)**2; b=np.sin(np.pi*v*T)**2; ck=(np.floor(uu*T)+np.floor(v*T))%2
cloth=np.where(ck>0,a**.5*(.55+.45*b),b**.5*(.55+.45*a)); cloth=np.clip(cloth*.85+.10*nz(np.exp(-(K/60)**2),5),0,1)
# leather: cells from a band of frequencies, plus micro grain
le=nz(np.exp(-((K-42)/20)**2),6); le=np.clip(1-np.abs(le)*.62,0,1)**1.0
leather=np.clip(.75*le+.25*u(nz(np.exp(-((K-230)/90)**2),7)),0,1)
Image.fromarray(np.uint8(np.dstack([wood,cloth,leather])*255)).save(OUT,quality=82,method=6)
Image.fromarray(np.uint8(np.dstack([wood,cloth,leather])*255)).save('/tmp/detail.png')
