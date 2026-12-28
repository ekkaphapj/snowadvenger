"""Gun and knife sounds, mixed from real CC0 recordings (credits: assets/audio/CREDITS.txt).
Usage: guns_sfx.py <layers dir: weapons/, foley/> <takes dir: gun/rifle, gun/pistol, gun/shotgun> <out dir>"""
import sys, subprocess, wave, numpy as np
from scipy.signal import butter, sosfilt, fftconvolve, resample_poly
L,K,OUT=sys.argv[1:4]; R=48000; g=np.random.default_rng(4)
def rd(f):
    b=subprocess.run(['ffmpeg','-v','error','-i',f,'-ac','1','-ar',str(R),'-f','f32le','-'],capture_output=True,check=True).stdout; return np.frombuffer(b,'<f4').astype(float)
def lay(f): return rd('%s/%s'%(L,f))
def f(x,a=None,b=None,o=2):
    if a and b: return sosfilt(butter(o,[a/(R/2),b/(R/2)],'band',output='sos'),x)
    return sosfilt(butter(o,(a or b)/(R/2),'high' if a else 'low',output='sos'),x)
def norm(x): return x/(np.max(np.abs(x))+1e-9)
def onset(x): i=np.argmax(np.abs(x)>.25*np.max(np.abs(x))); return x[max(0,i-40):]
def mix(n,parts):
    o=np.zeros(int(n*R))
    for x,gain,at in parts: i=int(at*R); k=min(len(x),len(o)-i); o[i:i+k]+=x[:k]*gain
    return o
def comp(x,thr,ratio,rel):   # gentle levelling, the way a loud take is prepared for small speakers
    e=0.; c=np.exp(-1/(rel*R)); env=np.empty(len(x)); a=np.abs(x)
    for i,v in enumerate(a): e=max(v,e*c); env[i]=e
    return x*np.where(env>thr,(thr/np.maximum(env,1e-9))**(1-1/ratio),1.)
def save(n,x,rate,p=.95,fade=.25):
    x=resample_poly(x,rate//100,R//100) if rate!=R else x; x=norm(x)*p; k=max(1,int(len(x)*fade)); x[-k:]*=np.linspace(1,0,k)**1.6
    w=wave.open('%s/%s.wav'%(OUT,n),'wb'); w.setparams((1,2,rate,0,'NONE','')); w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
    s=np.abs(np.fft.rfft(x))**2; q=np.fft.rfftfreq(len(x),1/rate); t=s.sum(); print('%-14s %.2fs low %2d%% mid %2d%% high %2d%%'%(n,len(x)/rate,100*s[q<250].sum()/t,100*s[(q>=250)&(q<2000)].sum()/t,100*s[q>=2000].sum()/t))
GUN={ # layers, take, length, body, mech, take gain, low shelf
 'pistol':('m1911','pistol/1911-45',.75,.85,.34,.62),'carbine':('m4','rifle/ar-15',.62,.85,.30,.62),
 'rifle':('m40','rifle/tikka',1.5,1.0,0,.80),'shotgun':('m870','shotgun/nova',1.2,1.05,0,.75)}
for n,(d,take,ln,b,m,tk) in GUN.items():
    for v in range(3):
        near=norm(onset(rd('%s/gun/%s-near-shot%d.flac'%(K,take,v%2+1)))); near=norm(comp(near,.16,3.2,.05))
        parts=[(norm(lay('weapons/%s/snap_%d.wav'%(d,v*2+1))),.95,0),(norm(lay('weapons/%s/body_%d.wav'%(d,v*2+1))),b,.0008),(near,tk,.0004)]
        if m: parts.append((norm(lay('weapons/%s/mech_%d.wav'%(d,v+1))),m,.014))
        x=mix(ln,parts); x=x+.22*f(x,60,190); x=np.tanh(norm(x)*2.1); save('gun_%s%d'%(n,v),f(x,a=35),44100 if n in('pistol','carbine') else 32000,.96)
# the valley answers: the same shots recorded from further off, coming back from the slopes
t=np.arange(int(2.6*R))/R
def answer(take,hits,cut):
    src=norm(comp(norm(onset(rd('%s/gun/%s-mid-shot1.flac'%(K,take)))),.2,2.5,.08))[:int(.9*R)]; o=np.zeros(len(t))
    for at,a,c in hits:
        spread=np.zeros(int(.16*R)); idx=g.integers(0,len(spread),26); spread[idx]=g.choice([-1,1],26)*np.exp(-idx/len(spread)*2.4); s=f(fftconvolve(src,spread),b=min(c,cut)); s=s/np.max(np.abs(s))*a; i=int(at*R); k=min(len(s),len(o)-i); o[i:i+k]+=s[:k]
    return f(o,a=60)
H=((.09,.55,3600),(.27,.9,2600),(.50,1.0,1900),(.82,.66,1400),(1.18,.42,1000),(1.62,.24,760))
save('gun_echo',answer('rifle/tikka',H,3600),22000,.9,.4)
room=np.random.default_rng(2).standard_normal(int(.7*R))*np.exp(-np.arange(int(.7*R))/R*9); room=f(room,170,5600); room[0:4]+=6
src=norm(onset(rd(K+'/gun/pistol/1911-45-near-shot1.flac')))[:int(.25*R)]; save('gun_room',fftconvolve(src,room)[:int(.8*R)],24000,.9,.4)
far=norm(comp(norm(onset(rd(K+'/gun/rifle/tikka-mid-shot2.flac'))),.12,3,.12)); save('gun_far',mix(1.5,[(f(far,45,1500),1,0),(f(far,60,700),.5,.23),(f(far,60,500),.3,.52)]),16000,.9,.4)
# handling
def one(n,src,rate=32000,p=.8,ln=None):
    x=lay(src); x=x if ln is None else x[:int(ln*R)]; save(n,f(x,a=70),rate,p,.2)
for a,b in {'mag_out':'weapons/m4/foley/mag_out_1.ogg','mag_in':'weapons/m4/foley/mag_in_2.ogg','bolt_home':'weapons/m4/foley/bolt_release_1.ogg','pistol_out':'weapons/m1911/foley/mag_out_1.ogg','pistol_in':'weapons/m1911/foley/mag_in_1.ogg','slide_home':'weapons/m1911/foley/bolt_release_2.ogg','shell_in':'weapons/m870/foley/shell_in_1.ogg','shell_in2':'weapons/m870/foley/shell_in_3.ogg','dry':'weapons/m4/foley/dry_1.ogg','draw':'foley/draw_rifle_2.ogg','draw_small':'foley/draw_pistol_2.ogg','knife_swing':'foley/knife_swing_1.ogg','knife_swing2':'foley/knife_swing_3.ogg','knife_hit':'foley/knife_hit_2.ogg'}.items(): one(a,b)
save('pump',mix(.62,[(lay('weapons/m870/foley/pump_back_1.ogg'),1,0),(lay('weapons/m870/foley/pump_forward_1.ogg'),1,.21)]),32000,.85,.15)
q=[lay('weapons/m40/foley/bolt_%s_1.ogg'%k) for k in ('up','back','forward','down')]; save('bolt',mix(1.0,[(q[0],.8,0),(q[1],1,.13),(q[2],1,.42),(q[3],.9,.62)]),32000,.8,.15)
