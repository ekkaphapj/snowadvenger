"""Posters, screens, notices and stains for the buildings: one atlas (assets/life/decor.webp) and the grime map."""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np, math, random, json, sys
R='/home/claude/snowadvenger/assets/'
S=2
W,H=2048,1024
A=Image.new('RGBA',(W*S//2*1,H*S//2*1),(0,0,0,0))   # drawn at full size, tiles are drawn at 2x and reduced
rects={}
rnd=random.Random(4); nr=np.random.RandomState(4)
def F(s,b=True): return ImageFont.truetype(R+'fonts/ui_%s.ttf'%('bold' if b else 'regular'),int(s*2))
def tile(name,x,y,w,h,fn,alpha=False):
    im=Image.new('RGBA',(w*2,h*2),(0,0,0,0) if alpha else (255,255,255,255)); d=ImageDraw.Draw(im)
    fn(im,d,w*2,h*2); im=im.resize((w,h),Image.LANCZOS); A.paste(im,(x,y)); rects[name]=[x,y,w,h]
def noise(w,h,o=5):
    a=np.zeros((h,w),np.float32); f=1
    for i in range(o):
        n=4*2**i; g=nr.rand(max(2,h*n//max(w,h)+2),max(2,w*n//max(w,h)+2)).astype(np.float32)
        a+=np.asarray(Image.fromarray(g).resize((w,h),Image.BICUBIC))/2**i; f+=1/2**i
    a-=a.min(); return a/a.max()
def paper(im,c=(236,230,214)):
    w,h=im.size; n=noise(w,h)[...,None]; im.paste(Image.fromarray(np.uint8(np.clip(np.array(c)*(0.90+0.12*n),0,255))).convert('RGBA'))
def ctext(d,w,y,t,f,c): d.text((w/2,y),t,font=f,fill=c,anchor='mt')
def antarctica(cx,cy,r):
    p=[]
    for i in range(72):
        a=i/72*2*math.pi; q=r*(0.86+0.10*math.sin(a*3+1)+0.05*math.sin(a*7)+0.04*math.sin(a*13+2))
        if 3.6<a<4.0: q*=1.32
        if 1.2<a<1.6: q*=0.72
        p.append((cx+q*math.cos(a)*1.15,cy+q*math.sin(a)))
    return p
def m_map(im,d,w,h):
    paper(im,(176,205,220)); 
    for i in range(1,12): d.line([(w*i/12,0),(w*i/12,h)],fill=(150,185,205),width=2); d.line([(0,h*i/12),(w,h*i/12)],fill=(150,185,205),width=2)
    for k,c in ((1.0,(238,243,246)),(0.8,(226,236,242)),(0.55,(212,226,236)),(0.3,(198,216,230))): d.polygon(antarctica(w*.5,h*.54,h*.38*k),fill=c,outline=(120,150,170))
    pts=[(w*.30,h*.70),(w*.38,h*.62),(w*.44,h*.50),(w*.53,h*.46),(w*.60,h*.36),(w*.69,h*.34)]
    d.line(pts,fill=(205,40,30),width=8,joint='curve')
    for p,n in zip(pts,("ALPHA","BRAVO","CHARLIE","DELTA","ZERO","OMEGA")): d.ellipse([p[0]-11,p[1]-11,p[0]+11,p[1]+11],fill=(205,40,30)); d.text((p[0]+16,p[1]-20),n,font=F(12),fill=(30,40,60))
    d.rectangle([0,0,w,h*.10],fill=(24,52,84)); ctext(d,w,h*.018,"แผนที่เส้นทางสำรวจ ALPHA - OMEGA",F(16),(240,240,230))
def m_safety(im,d,w,h):
    paper(im,(245,196,40)); d.polygon([(w*.5,h*.10),(w*.84,h*.46),(w*.16,h*.46)],fill=(20,20,20)); d.polygon([(w*.5,h*.17),(w*.76,h*.43),(w*.24,h*.43)],fill=(245,196,40))
    d.rectangle([w*.47,h*.25,w*.53,h*.36],fill=(20,20,20)); d.ellipse([w*.465,h*.375,w*.535,h*.41],fill=(20,20,20))
    ctext(d,w,h*.52,"ระวังอุณหภูมิต่ำ",F(20),(20,20,20)); ctext(d,w,h*.64,"สวมชุดปฏิบัติการ",F(16),(20,20,20)); ctext(d,w,h*.73,"ทุกครั้งก่อนออกนอกอาคาร",F(13),(20,20,20)); d.rectangle([0,h*.86,w,h],fill=(20,20,20)); ctext(d,w,h*.89,"-60°C",F(18),(245,196,40))
def m_bear(im,d,w,h):
    paper(im,(178,34,30)); ctext(d,w,h*.05,"พบหมี อย่าวิ่ง!",F(21),(255,255,255))
    d.ellipse([w*.22,h*.36,w*.74,h*.66],fill=(248,248,244)); d.ellipse([w*.62,h*.28,w*.86,h*.48],fill=(248,248,244)); d.ellipse([w*.80,h*.36,w*.92,h*.45],fill=(248,248,244)); d.ellipse([w*.89,h*.38,w*.925,h*.41],fill=(20,20,20)); d.ellipse([w*.75,h*.33,w*.775,h*.35],fill=(20,20,20)); d.ellipse([w*.64,h*.25,w*.71,h*.31],fill=(248,248,244))
    for x in (.27,.38,.56,.66): d.rounded_rectangle([w*x,h*.56,w*(x+.09),h*.77],12,fill=(248,248,244))
    ctext(d,w,h*.81,"ถอยช้า ๆ แล้ววิทยุแจ้งศูนย์",F(13),(255,255,255)); ctext(d,w,h*.89,"พกปืนทุกครั้งที่ออกเกิน 100 เมตร",F(10.5),(255,220,200))
def mount(im,d,w,h,sky,aur=False):
    a=np.linspace(0,1,h)[:,None,None]; g=np.array(sky[0])*(1-a)+np.array(sky[1])*a; im.paste(Image.fromarray(np.uint8(np.broadcast_to(g,(h,w,3)))).convert('RGBA')); d=ImageDraw.Draw(im)
    if aur:
        o=Image.new('RGBA',(w,h)); e=ImageDraw.Draw(o)
        for k in range(5): e.line([(x,h*(.2+.05*k)+math.sin(x/w*7+k)*h*.06) for x in range(0,w,8)],fill=(80,255,160,90),width=int(h*.07))
        o=o.filter(ImageFilter.GaussianBlur(h*.03)); im.alpha_composite(o); d=ImageDraw.Draw(im)
    for lay,c in ((.45,(150,175,205)),(.6,(205,220,235)),(.78,(240,246,250))):
        p=[(0,h)]; y=h*lay
        for x in range(0,w+1,w//14): p.append((x,y+rnd.uniform(-1,1)*h*.13*(1.2-lay)))
        d.polygon(p+[(w,h)],fill=c)
def m_photo1(im,d,w,h): mount(im,d,w,h,((60,110,180),(240,190,150)))
def m_photo2(im,d,w,h): mount(im,d,w,h,((8,14,40),(20,60,80)),True)
def m_white(im,d,w,h):
    im.paste((246,248,249,255),(0,0,w,h)); f=F(12,False)
    d.text((w*.04,h*.05),"แผนสัปดาห์นี้",font=F(17),fill=(190,40,40)); 
    for i,t in enumerate(("1. เก็บแกนน้ำแข็ง ชั้น 340 ม.","2. ตรวจรอยแยก กม. 1.2","3. ติดต่อ K-7 !!! ไม่ตอบ 9 วัน","4. ซ่อมฮีตเตอร์ห้องนอน")): d.text((w*.05,h*(.24+.12*i)),t,font=f,fill=(30,60,140) if i!=2 else (190,40,40))
    x0,y0=w*.58,h*.85; d.line([(x0,h*.12),(x0,y0),(w*.95,y0)],fill=(40,40,40),width=5)
    d.line([(x0+i*(w*.37)/24,y0-h*.05-(i/24)**2.2*h*.6-rnd.random()*h*.05) for i in range(25)],fill=(190,40,40),width=6,joint='curve'); d.text((w*.62,h*.13),"อุณหภูมิใต้น้ำแข็ง ?",font=f,fill=(30,60,140)); d.ellipse([w*.86,h*.2,w*.98,h*.42],outline=(190,40,40),width=5)
def m_cork(im,d,w,h):
    n=noise(w,h,7)[...,None]; g=nr.rand(h,w,1)*.25; im.paste(Image.fromarray(np.uint8(np.clip(np.array((178,132,84))*(.75+.3*n+g-.12),0,255))).convert('RGBA')); d=ImageDraw.Draw(im); d.rectangle([0,0,w-1,h-1],outline=(110,75,45),width=14)
    T=[("เวรทำครัว",(250,250,245)),("หาย! ถุงมือซ้าย",(255,236,150)),("ประชุม 08:00",(200,230,250)),("เมนูวันศุกร์",(250,220,220)),("ตารางเวรยาม",(250,250,245)),("ห้ามออกคนเดียว",(255,190,170))]
    for i,(t,c) in enumerate(T):
        x=w*(.05+.31*(i%3))+rnd.uniform(-8,8); y=h*(.08+.45*(i//3))+rnd.uniform(-8,8); q=Image.new('RGBA',(int(w*.27),int(h*.37)),c+(255,)); e=ImageDraw.Draw(q); e.text((q.width/2,8),t,font=F(9.5),fill=(40,40,50),anchor='mt')
        for k in range(5): e.line([(14,54+k*24),(q.width-rnd.randint(16,70),54+k*24)],fill=(150,150,155),width=4)
        q=q.rotate(rnd.uniform(-5,5),expand=True,resample=Image.BICUBIC); im.alpha_composite(q,(int(x),int(y))); d.ellipse([x+q.width/2-8,y+2,x+q.width/2+8,y+18],fill=(200,40,40))
def scr(im): im.paste((6,16,24,255),(0,0,im.width,im.height))
def m_scr1(im,d,w,h):
    scr(im); 
    for i in range(1,8): d.line([(w*i/8,0),(w*i/8,h)],fill=(16,40,52),width=2); d.line([(0,h*i/8),(w,h*i/8)],fill=(16,40,52),width=2)
    for c,k in (((80,230,180),.4),((255,170,60),.65),((90,170,255),.8)): d.line([(x,h*k+math.sin(x*.03+k*9)*h*.08+rnd.uniform(-6,6)) for x in range(0,w,6)],fill=c,width=5)
    d.rectangle([0,0,w,h*.12],fill=(20,70,90)); d.text((12,6),"SEISMIC / ALPHA",font=F(10),fill=(200,240,240))
def m_scr2(im,d,w,h):
    scr(im); 
    for k in range(5): d.polygon(antarctica(w*.5,h*.55,h*(.40-.07*k)),outline=(40,150+20*k,190),width=3)
    for i in range(40): 
        a=i/40*12; r=i/40*h*.22; d.ellipse([w*.62+r*math.cos(a)-7,h*.42+r*math.sin(a)-7,w*.62+r*math.cos(a)+7,h*.42+r*math.sin(a)+7],fill=(230,240,255,200))
    d.text((12,8),"พายุ: ใกล้เข้ามา",font=F(12),fill=(255,190,80))
def m_scr3(im,d,w,h):
    scr(im)
    for i in range(13): d.text((14,10+i*h*.073),"".join(rnd.choice("01 ABCDEF:/.-") for _ in range(rnd.randint(14,34))),font=F(8.5,False),fill=(90,240,140))
    d.text((14,h*.9),"> K-7 ... NO SIGNAL",font=F(10),fill=(255,90,80))
def m_scr4(im,d,w,h):
    scr(im)
    for i in range(3):
        c=((80,240,120),(90,190,255),(255,210,80))[i]; y=h*(.22+.28*i); p=[]
        for x in range(0,w,5):
            q=(x%120)/120; p.append((x,y-(h*.13 if .45<q<.5 else (-h*.06 if .5<=q<.55 else math.sin(q*6.28)*4))))
        d.line(p,fill=c,width=5); d.text((w*.82,y-h*.08),("72","98","16")[i],font=F(15),fill=c)
def m_rack(im,d,w,h):
    im.paste((22,24,28,255),(0,0,w,h))
    for i in range(12):
        y=h*(.02+.081*i); d.rectangle([w*.05,y,w*.95,y+h*.07],fill=(38,42,48),outline=(12,12,14),width=3)
        for k in range(9): d.line([(w*(.35+k*.05),y+10),(w*(.35+k*.05),y+h*.07-10)],fill=(16,17,20),width=6)
        for k in range(4): d.ellipse([w*(.09+k*.055),y+h*.025,w*(.09+k*.055)+12,y+h*.025+12],fill=rnd.choice([(60,255,110),(60,255,110),(255,180,40),(60,160,255),(40,44,50)]))
def m_books(im,d,w,h):
    im.paste((40,28,20,255),(0,0,w,h)); x=6
    while x<w-20:
        b=rnd.randint(18,44); t=rnd.randint(0,int(h*.25)); c=rnd.choice([(140,40,36),(36,70,110),(48,90,60),(190,160,90),(60,60,66),(120,80,130),(200,196,184)]); d.rectangle([x,t,x+b,h],fill=c); d.rectangle([x+4,t+h*.15,x+b-4,t+h*.22],fill=(230,215,170)); d.line([(x+b,t),(x+b,h)],fill=(15,12,10),width=4); x+=b+3
def m_eye(im,d,w,h):
    paper(im,(246,246,242))
    for i,t in enumerate(("E","F P","T O Z","L P E D","P E C F D","E D F C Z P")): ctext(d,w,h*(.05+[0,.27,.45,.60,.73,.84][i]),t,F([44,28,20,15,12,9][i]),(20,20,20))
def m_period(im,d,w,h):
    paper(im,(240,240,236)); C=[(230,120,110),(240,190,110),(150,200,150),(130,180,220),(200,160,210),(235,220,120)]
    for r in range(7):
        for c in range(18):
            if (r==0 and 0<c<17) or (r in(1,2) and 1<c<12): continue
            x=w*(.03+c*.0525); y=h*(.17+r*.115); d.rectangle([x,y,x+w*.047,y+h*.10],fill=C[(c*2+r)//5%6]); 
    ctext(d,w,h*.03,"ตารางธาตุ",F(15),(40,40,50))
def m_exit(im,d,w,h): im.paste((10,120,66,255),(0,0,w,h)); ctext(d,w,h*.12,"ทางออก  EXIT",F(22),(240,255,245))
def m_ext(im,d,w,h): im.paste((190,24,20,255),(0,0,w,h)); d.rounded_rectangle([w*.36,h*.24,w*.64,h*.72],22,fill=(255,255,255)); d.rectangle([w*.44,h*.12,w*.56,h*.24],fill=(255,255,255)); ctext(d,w,h*.76,"ถังดับเพลิง",F(12),(255,255,255))
def m_clock(im,d,w,h):
    im.paste((228,230,228,255),(0,0,w,h)); d.ellipse([6,6,w-6,h-6],fill=(250,250,248),outline=(30,34,40),width=14)
    for i in range(12): a=i/12*6.283; d.line([(w/2+math.cos(a)*w*.36,h/2+math.sin(a)*w*.36),(w/2+math.cos(a)*w*.42,h/2+math.sin(a)*w*.42)],fill=(30,34,40),width=8)
    d.line([(w/2,h/2),(w*.68,h*.36)],fill=(20,20,24),width=12); d.line([(w/2,h/2),(w*.40,h*.16)],fill=(20,20,24),width=8)
def m_panel(im,d,w,h):
    im.paste((92,102,104,255),(0,0,w,h)); d.rectangle([5,5,w-5,h-5],outline=(50,56,58),width=6)
    for i in range(3): x=w*(.18+.3*i); d.ellipse([x-w*.11,h*.08,x+w*.11,h*.08+w*.22],fill=(240,240,232),outline=(20,20,22),width=8); a=rnd.uniform(3.4,6); d.line([(x,h*.08+w*.11),(x+math.cos(a)*w*.08,h*.08+w*.11+math.sin(a)*w*.08)],fill=(200,30,20),width=6)
    for r in range(3):
        for c in range(7): x=w*(.09+c*.125); y=h*(.52+r*.155); d.rounded_rectangle([x,y,x+w*.08,y+h*.10],8,fill=rnd.choice([(200,50,40),(60,170,80),(230,190,60),(40,44,48),(210,214,214)]))
def m_ctrl(im,d,w,h): # window blind
    for i in range(16): c=200+int(28*math.sin(i*1.3)); d.rectangle([0,h*i/16,w,h*(i+1)/16],fill=(c,c-4,c-14)); d.line([(0,h*i/16),(w,h*i/16)],fill=(120,118,110),width=6)
def m_label(im,d,w,h): paper(im,(240,238,228)); d.rectangle([0,0,w,h*.28],fill=(200,60,40)); ctext(d,w,h*.02,"เสบียง",F(13),(255,255,255)); [d.rectangle([w*(.1+i*.045),h*.42,w*(.1+i*.045)+rnd.choice([5,9,14]),h*.72],fill=(20,20,20)) for i in range(18)]; ctext(d,w,h*.75,"ALPHA-%d"%rnd.randint(100,999),F(10),(40,40,40))
def m_target(im,d,w,h):
    paper(im,(238,232,214))
    for i in range(6): r=w*(.46-.075*i); d.ellipse([w/2-r,h/2-r,w/2+r,h/2+r],fill=(30,30,32) if i>2 else (238,232,214),outline=(120,120,120),width=4)
    for i in range(9): x=w/2+rnd.gauss(0,w*.13); y=h/2+rnd.gauss(0,w*.13); d.ellipse([x-9,y-9,x+9,y+9],fill=(140,120,90))
def m_flag(im,d,w,h):
    for a,b,c in ((0,1/6,(190,30,45)),(1/6,2/6,(244,244,244)),(2/6,4/6,(45,42,74)),(4/6,5/6,(244,244,244)),(5/6,1,(190,30,45))): d.rectangle([0,h*a,w,h*b],fill=c)
def m_bio(im,d,w,h):
    paper(im,(222,150,30)); 
    for a in (90,210,330): x=w/2+math.cos(math.radians(a-180))*w*.17; y=h*.42+math.sin(math.radians(a-180))*w*.17; d.arc([x-w*.17,y-w*.17,x+w*.17,y+w*.17],0,360,fill=(20,20,20),width=20)
    d.ellipse([w*.44,h*.42-w*.06,w*.56,h*.42+w*.06],fill=(20,20,20)); ctext(d,w,h*.76,"เขตชีวภัย ห้ามเข้า",F(13),(20,20,20)); 
    n=noise(w,h); a=np.array(im).astype(float); a[...,:3]*=(.55+.55*n)[...,None]; im.paste(Image.fromarray(np.uint8(np.clip(a,0,255))))
def m_menu(im,d,w,h):
    im.paste((34,44,40,255),(0,0,w,h)); d.rectangle([0,0,w-1,h-1],outline=(140,100,60),width=16); ctext(d,w,h*.08,"เมนูวันนี้",F(17),(255,240,190))
    for i,t in enumerate(("ข้าวต้มปลา","แกงส้มแห้ง","กาแฟดำ (เหลือน้อย)","ไข่ผง... อีกแล้ว")): ctext(d,w,h*(.30+.15*i),t,F(12.5,False),(235,240,235))
# --- with alpha, for the derelict places
def bl(im,r): return im.filter(ImageFilter.GaussianBlur(r))
def rough(im,k=.55):
    a=np.array(im).astype(np.float32); n=noise(im.width,im.height,7); a[...,3]*=np.clip((n-.18)*3.2,0,1)*k+(1-k)*np.clip((n-.05)*5,0,1); im.paste(Image.fromarray(np.uint8(np.clip(a,0,255))))
BL=(74,6,8,235)
def hand(d,x,y,s,flip,rot,drag):
    f=[(-.34,-.55,.30),(-.13,-.78,.36),(.07,-.84,.38),(.26,-.70,.34)]
    ca,sa=math.cos(rot),math.sin(rot); T=lambda px,py:(x+s*(px*flip*ca-py*sa),y+s*(px*flip*sa+py*ca))
    p=[T(math.cos(t)*.36,math.sin(t)*.40) for t in [i/16*6.283 for i in range(16)]]; d.polygon(p,fill=BL)
    for fx,fy,l in f:
        a=T(fx*.75,-.25); b=T(fx,fy); d.line([a,b],fill=BL,width=int(s*.17)); r=s*.095; d.ellipse([b[0]-r,b[1]-r,b[0]+r,b[1]+r],fill=BL)
    a=T(.30,.05); b=T(.62,-.22); d.line([a,b],fill=BL,width=int(s*.18)); d.ellipse([b[0]-s*.09,b[1]-s*.09,b[0]+s*.09,b[1]+s*.09],fill=BL)
    for k in range(drag):
        px=rnd.uniform(-.3,.3); a=T(px,.2); d.line([a,(a[0]+rnd.uniform(-4,4),a[1]+s*rnd.uniform(.6,2.0))],fill=(74,6,8,190),width=rnd.randint(4,12))
def m_hands(im,d,w,h): hand(d,w*.32,h*.36,w*.25,1,-.15,7); hand(d,w*.72,h*.46,w*.24,-1,.25,6); im.paste(bl(im,1.5)); rough(im)
def m_claw(im,d,w,h):
    for k in range(4):
        x=w*(.2+.19*k); p=[(x+math.sin(t*2)*w*.05-t*w*.10+w*.05,h*(.05+t*.9)) for t in [i/20 for i in range(21)]]
        for i in range(20): ww=int((1-abs(i/20-.4)*1.4)*w*.045)+3; d.line([p[i],p[i+1]],fill=(12,12,14,240),width=ww); d.line([(p[i][0]+ww/2+2,p[i][1]),(p[i+1][0]+ww/2+2,p[i+1][1])],fill=(190,190,185,170),width=4)
def m_splat(im,d,w,h):
    for i in range(26): r=rnd.uniform(.02,.17)*w; a=rnd.random()*6.28; q=abs(rnd.gauss(0,.17))*w; x=w/2+math.cos(a)*q; y=h/2+math.sin(a)*q; d.ellipse([x-r,y-r,x+r,y+r],fill=(60,5,7,225))
    for i in range(60): r=rnd.uniform(.004,.018)*w; a=rnd.random()*6.28; q=rnd.uniform(.25,.47)*w; x=w/2+math.cos(a)*q; y=h/2+math.sin(a)*q; d.ellipse([x-r,y-r,x+r,y+r],fill=(60,5,7,225))
    im.paste(bl(im,4)); a=np.array(im); al=a[...,3].astype(float); a[...,3]=np.clip((al-70)*2.2,0,225); im.paste(Image.fromarray(a)); rough(im,.35)
def graf(t,c,s):
    def f(im,d,w,h):
        for i,l in enumerate(t.split("|")): d.text((w/2,h*(.04+i*.46)),l,font=F(s),fill=c,anchor='mt')
        for i in range(12): x=rnd.uniform(.12,.88)*w; y=h*rnd.uniform(.35,.6); d.line([(x,y),(x,y+rnd.uniform(.1,.4)*h)],fill=c[:3]+(170,),width=rnd.randint(3,7))
        rough(im,.5)
    return f
def m_papers(im,d,w,h):
    for i in range(11):
        c=rnd.randint(196,238); q=Image.new('RGBA',(int(w*.21),int(w*.29)),(c,c-3,c-12,255)); e=ImageDraw.Draw(q)
        for k in range(8): e.line([(9,14+k*13),(q.width-rnd.randint(9,46),14+k*13)],fill=(110,110,115,255),width=3)
        q=q.rotate(rnd.uniform(0,360),expand=True,resample=Image.BICUBIC); im.alpha_composite(q,(int(rnd.uniform(0,.94)*(w-q.width)),int(rnd.uniform(0,.94)*(h-q.height))))
def m_crack(im,d,w,h):
    def go(x,y,a,l,t):
        while l>0 and t>1: nx=x+math.cos(a)*18; ny=y+math.sin(a)*18; d.line([(x,y),(nx,ny)],fill=(16,17,18,230),width=int(t)); x,y=nx,ny; a+=rnd.uniform(-.5,.5); l-=18; t*=.975; (go(x,y,a+rnd.choice([-.9,.9]),l*.5,t*.7) if rnd.random()<.13 else None)
    for a in (.2,1.7,2.8,4.1,5.2): go(w/2,h/2,a,w*.62,9)
def m_frost(im,d,w,h):
    n=noise(w,h,8); yy=np.linspace(0,1,h)[:,None]; e=np.clip((n*.9+yy*1.15-.92)*2.4,0,1)*np.clip(np.minimum(np.linspace(0,1,w),np.linspace(1,0,w))*7,0,1); im.paste(Image.fromarray(np.dstack([np.full((h,w),226,np.uint8),np.full((h,w),238,np.uint8),np.full((h,w),248,np.uint8),np.uint8(e*235)])))
def m_leaf(im,d,w,h):
    for i in range(15):
        a=math.radians(-90+rnd.uniform(-75,75)); l=h*rnd.uniform(.5,.92); x,y=w/2,h*.99; c=(rnd.randint(30,60),rnd.randint(95,140),rnd.randint(40,66),255); p=[];q=[]
        for k in range(13): t=k/12; px=x+math.cos(a)*l*t; py=y+math.sin(a)*l*t+t*t*h*.12; o=math.sin(t*3.0+.1)*w*.045; p.append((px+o,py)); q.append((px-o,py))
        d.polygon(p+q[::-1],fill=c); d.line([((a1[0]+b1[0])/2,a1[1]) for a1,b1 in zip(p,q)],fill=(90,150,80,255),width=4)
# row 1
tile('map',0,0,384,256,m_map); tile('white',384,0,384,192,m_white); tile('cork',768,0,320,224,m_cork); tile('photo1',1088,0,224,150,m_photo1); tile('photo2',1312,0,224,150,m_photo2); tile('period',1536,0,300,180,m_period); tile('exit',384,192,192,56,m_exit); tile('flag',576,192,100,62,m_flag); tile('label',676,192,84,62,m_label)
tile('scr1',1088,150,192,128,m_scr1); tile('scr2',1280,150,192,128,m_scr2); tile('scr3',1536,180,192,128,m_scr3); tile('scr4',1728,180,192,128,m_scr4)
tile('safety',0,256,192,270,m_safety); tile('bear',192,256,192,270,m_bear); tile('rack',384,256,160,320,m_rack); tile('books',544,256,224,112,m_books); tile('panel',544,368,224,170,m_panel); tile('eye',768,224,140,210,m_eye); tile('menu',908,224,176,210,m_menu); tile('target',768,434,170,170,m_target); tile('clock',1836,0,150,150,m_clock); tile('ext',938,434,110,150,m_ext); tile('blind',1088,278,160,160,m_ctrl); tile('bio',1248,278,190,220,m_bio)
# alpha half
tile('hands',0,600,288,360,m_hands,True); tile('claw',290,600,220,300,m_claw,True); tile('splat',512,610,300,300,m_splat,True); tile('graf1',820,620,420,130,graf("มันยังอยู่ข้างล่าง",(110,10,10,235),34),True); tile('graf2',820,756,420,190,graf("อย่าเปิดไฟ|มันเห็นเรา",(22,22,24,235),36),True)
tile('papers',1250,520,320,320,m_papers,True); tile('crack',1576,320,300,300,m_crack,True); tile('frost',1576,630,460,200,m_frost,True); tile('leaf',1576,836,190,180,m_leaf,True); tile('graf3',1250,850,320,150,graf("ช่วยด้วย|วันที่ 23",(110,10,10,235),30),True)
A.save('/home/claude/art/out/decor.png'); json.dump(rects,open('/home/claude/art/out/decor.json','w'))
print("const UV := {"+", ".join('"%s": Rect2(%d, %d, %d, %d)'%(k,*v) for k,v in rects.items())+"}")
A.save(R+'life/decor.webp',quality=90,exact=True)
# grime: R broad stains, G streaks running down, B fine grain, tileable
N=512
def tn(fr,sd):
    r=np.random.RandomState(sd); f=np.fft.fft2(r.randn(N,N)); k=np.hypot(np.fft.fftfreq(N)*N,np.fft.fftfreq(N)[:,None]*N); g=np.real(np.fft.ifft2(f*np.exp(-((k-fr)/(fr*.8))**2))); g=(g-g.mean())/g.std(); return np.clip(.5+g*.2,0,1)
r=np.random.RandomState(9); f=np.fft.fft2(r.randn(N,N)); kx=np.abs(np.fft.fftfreq(N)*N); ky=np.abs(np.fft.fftfreq(N)[:,None]*N); st=np.real(np.fft.ifft2(f*np.exp(-(kx/40)**2-(ky/3)**2)*(kx>2))); st=np.clip(.5+st/st.std()*.2,0,1)
Image.fromarray(np.uint8(np.dstack([tn(4,1)*.6+tn(11,2)*.4,st,tn(90,3)])*255)).save(R+'life/grime.webp',quality=88)
