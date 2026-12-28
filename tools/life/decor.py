"""Posters, screens, notices and stains for the buildings: one atlas (assets/life/decor.webp) and the grime map."""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np, math, random, json, sys
R='/home/claude/snowadvenger/assets/'
S=2
W,H=2048,1024
HD=Image.new('RGBA',(W*2,H*2),(0,0,0,0))   # assets/life/decor_hd.webp, for computers
A=Image.new('RGBA',(W*S//2*1,H*S//2*1),(0,0,0,0))   # drawn at full size, tiles are drawn at 2x and reduced
rects={}
import os; HERE=os.path.dirname(os.path.abspath(__file__))+'/'
rnd=random.Random(4); nr=np.random.RandomState(4)
def F(s,b=True): return ImageFont.truetype(R+'fonts/ui_%s.ttf'%('bold' if b else 'regular'),int(s*2))
def tile(name,x,y,w,h,fn,alpha=False):
    im=Image.new('RGBA',(w*2,h*2),(0,0,0,0) if alpha else (255,255,255,255)); d=ImageDraw.Draw(im)
    fn(im,d,w*2,h*2); HD.paste(im,(x*2,y*2)); im=im.resize((w,h),Image.LANCZOS); A.paste(im,(x,y)); rects[name]=[x,y,w,h]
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
    n=noise(w,h,7); yy,xx=np.mgrid[0:h,0:w]; mk=Image.new('L',(w,h)); ImageDraw.Draw(mk).polygon(antarctica(w*.5,h*.56,h*.40),fill=255); soft=np.asarray(mk.filter(ImageFilter.GaussianBlur(26)))/255.; k=np.asarray(mk)/255.
    e=np.clip(soft*1.5-.3,0,1)*(.55+.6*n); gy,gx=np.gradient(np.asarray(Image.fromarray(np.uint8(e*255)).filter(ImageFilter.GaussianBlur(1.6))).astype(float)); sh=np.clip(1+(gx+gy)*.05,.72,1.25)
    land=np.array((226,236,240))*(sh[...,None]); sea=np.array((132,176,200))*(.80+.30*soft+.05*n)[...,None]; g=sea*(1-k[...,None])+land*k[...,None]
    for lv in np.arange(.15,1.1,.09): c=np.abs(e-lv)<.0035; g[c&(k>0)]=(150,176,192)
    im.paste(Image.fromarray(np.uint8(np.clip(g,0,255))).convert('RGBA')); d=ImageDraw.Draw(im); d.line(antarctica(w*.5,h*.56,h*.40)+antarctica(w*.5,h*.56,h*.40)[:1],fill=(70,104,130),width=2)
    for i in range(1,12): d.line([(w*i/12,h*.1),(w*i/12,h)],fill=(104,146,172),width=1); d.line([(0,h*i/12),(w,h*i/12)],fill=(104,146,172),width=1)
    pts=[(w*.29,h*.72),(w*.37,h*.64),(w*.43,h*.52),(w*.53,h*.48),(w*.60,h*.38),(w*.69,h*.36)]; d.line(pts,fill=(255,255,255),width=9,joint='curve'); d.line(pts,fill=(206,44,30),width=5,joint='curve')
    for p,t in zip(pts,("ALPHA","BRAVO","CHARLIE","DELTA","ZERO","OMEGA")): d.ellipse([p[0]-8,p[1]-8,p[0]+8,p[1]+8],fill=(206,44,30),outline=(255,255,255),width=2); d.text((p[0]+13,p[1]-13),t,font=F(8.5),fill=(24,40,62),stroke_width=2,stroke_fill=(240,246,248))
    cx,cy,r=w*.10,h*.84,h*.10; d.ellipse([cx-r,cy-r,cx+r,cy+r],outline=(24,52,84),width=2)
    for a in range(4): t=a*math.pi/2; d.polygon([(cx+math.cos(t)*r*.95,cy+math.sin(t)*r*.95),(cx+math.cos(t+.8)*r*.2,cy+math.sin(t+.8)*r*.2),(cx+math.cos(t-.8)*r*.2,cy+math.sin(t-.8)*r*.2)],fill=(206,44,30) if a==3 else (24,52,84))
    d.rectangle([0,0,w,h*.10],fill=(20,46,74)); ctext(d,w,h*.02,"แผนที่เส้นทางสำรวจ ALPHA - OMEGA",F(13),(240,240,230))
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
def shot(im,n): im.paste(Image.open(HERE+n).convert('RGBA').resize(im.size,Image.LANCZOS)) # taken in the game
def m_photo1(im,d,w,h): shot(im,'photo1.jpg')
def m_photo2(im,d,w,h): shot(im,'photo2.jpg')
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
def scr(im,a=(5,14,24),b=(10,28,44)):
    w,h=im.size; t=np.linspace(0,1,h)[:,None,None]; g=np.array(a)*(1-t)+np.array(b)*t; im.paste(Image.fromarray(np.uint8(np.broadcast_to(g,(h,w,3)))).convert('RGBA'))
def glowline(im,p,c,wd):
    o=Image.new('RGBA',im.size); ImageDraw.Draw(o).line(p,fill=c+(150,),width=wd*4,joint='curve'); im.alpha_composite(o.filter(ImageFilter.GaussianBlur(wd*2))); ImageDraw.Draw(im).line(p,fill=c+(255,),width=wd,joint='curve')
def bar(d,w,h,t,c): d.rectangle([0,0,w,h*.115],fill=(14,46,66)); d.rectangle([0,h*.115,w,h*.115+2],fill=c); d.text((w*.03,h*.012),t,font=F(8.5),fill=(214,238,248))
def m_scr1(im,d,w,h):
    scr(im); d=ImageDraw.Draw(im)
    for i in range(1,16): d.line([(w*i/16,0),(w*i/16,h)],fill=(18,44,60),width=1)
    for i in range(1,10): d.line([(0,h*i/10),(w,h*i/10)],fill=(18,44,60),width=1)
    for c,k,sd in (((90,240,190),.32,1),((255,180,80),.58,2),((100,180,255),.82,3)):
        r=np.random.RandomState(sd); q=np.convolve(r.randn(w+40),np.ones(5)/5,'same')[20:20+w]; env=.25+np.exp(-((np.arange(w)/w-.3*sd+.05)/.09)**2)*1.6; glowline(im,[(x,h*k+q[x]*env[x]*h*.055) for x in range(0,w,2)],c,2)
    d=ImageDraw.Draw(im); bar(d,w,h,"SEISMIC  •  ALPHA",(90,240,190)); d.text((w*.78,h*.012),"12 Hz",font=F(8.5),fill=(90,240,190))
def m_scr2(im,d,w,h):
    n=noise(w,h,6); yy,xx=np.mgrid[0:h,0:w]; x=(xx-w*.60)/h; y=(yy-h*.52)/h; r=np.hypot(x,y); a=np.arctan2(y,x); sp=.5+.5*np.sin(a*2+r*17); st=np.clip((sp*.75+n*.7-.42)*np.exp(-(r/.40)**2)*1.9,0,1)
    sea=np.array((8,30,46)); land=np.array((40,66,78)); mk=Image.new('L',(w,h)); ImageDraw.Draw(mk).polygon(antarctica(w*.46,h*.60,h*.40),fill=255); k=(np.asarray(mk)/255.)[...,None]
    b=sea*(1-k)+land*(.8+.5*n[...,None])*k; pal=np.array([(40,120,190),(70,210,170),(250,220,90),(240,110,60),(250,250,255)],float); q=st*3.999; i=q.astype(int); f=(q-i)[...,None]; c=pal[i]*(1-f)+pal[np.minimum(i+1,4)]*f; al=np.clip(st*2.2,0,.92)[...,None]
    im.paste(Image.fromarray(np.uint8(b*(1-al)+c*al)).convert('RGBA')); d=ImageDraw.Draw(im)
    for i in range(1,8): d.line([(w*i/8,0),(w*i/8,h)],fill=(30,66,84),width=1)
    for i in range(1,6): d.line([(0,h*i/6),(w,h*i/6)],fill=(30,66,84),width=1)
    bar(d,w,h,"เรดาร์พายุ",(255,190,80)); d.text((w*.66,h*.012),"ใกล้เข้ามา",font=F(8.5),fill=(255,190,80))
    for t,q in (("ALPHA",(.20,.74)),("OMEGA",(.62,.36))): d.ellipse([w*q[0]-5,h*q[1]-5,w*q[0]+5,h*q[1]+5],fill=(255,255,255)); d.text((w*q[0]+10,h*q[1]-12),t,font=F(7),fill=(255,255,255))
def m_scr3(im,d,w,h):
    scr(im)
    for i in range(13): d.text((14,10+i*h*.073),"".join(rnd.choice("01 ABCDEF:/.-") for _ in range(rnd.randint(14,34))),font=F(8.5,False),fill=(90,240,140))
    d.text((14,h*.9),"> K-7 ... NO SIGNAL",font=F(10),fill=(255,90,80))
def m_scr4(im,d,w,h):
    scr(im,(3,8,12),(4,16,22)); d=ImageDraw.Draw(im)
    for i in range(3):
        c=((90,250,140),(100,200,255),(255,214,90))[i]; y=h*(.24+.27*i); p=[]
        for x in range(0,int(w*.74),2):
            q=(x%96)/96
            if i==0: v=1.0*math.exp(-((q-.50)/.012)**2)-.28*math.exp(-((q-.535)/.012)**2)-.16*math.exp(-((q-.465)/.010)**2)+.20*math.exp(-((q-.72)/.05)**2)+.12*math.exp(-((q-.36)/.03)**2)
            elif i==1: v=.75*math.exp(-((q-.35)/.11)**2)+.28*math.exp(-((q-.62)/.09)**2)
            else: v=.45+.38*math.sin(x*.022)
            p.append((x,y+h*.07-v*h*.15))
        glowline(im,p,c,2); d=ImageDraw.Draw(im); d.text((w*.77,y-h*.10),("72","98","16")[i],font=F(17),fill=c); d.text((w*.77,y-h*.155),("HR","SpO2","RESP")[i],font=F(5.5),fill=c)
def m_rack(im,d,w,h):
    im.paste((16,18,21,255),(0,0,w,h)); u=h/13
    for i in range(13):
        y=u*i+2; k=(0,1,0,2,0,0,1,0,2,0,1,0,3)[i]; d.rounded_rectangle([w*.03,y,w*.97,y+u-4],5,fill=(44,48,54)); d.line([(w*.04,y+2),(w*.96,y+2)],fill=(84,90,98),width=2); d.line([(w*.04,y+u-6),(w*.96,y+u-6)],fill=(20,22,25),width=2)
        for q in (.06,.94): d.ellipse([w*q-5,y+u/2-7,w*q+5,y+u/2+3],fill=(120,126,132),outline=(20,20,22))
        if k==0:
            for c in range(7):
                x=w*(.13+c*.085); d.rounded_rectangle([x,y+8,x+w*.072,y+u-12],3,fill=(26,29,33),outline=(70,76,84)); d.line([(x+w*.018,y+14),(x+w*.018,y+u-18)],fill=(90,96,104),width=3); d.ellipse([x+w*.045,y+u-24,x+w*.045+7,y+u-17],fill=rnd.choice([(70,255,130),(70,255,130),(80,170,255),(255,180,50)]))
            for c in range(3): d.ellipse([w*(.77+c*.05),y+u*.36,w*(.77+c*.05)+8,y+u*.36+8],fill=rnd.choice([(70,255,130),(70,255,130),(40,46,50)]))
        elif k==1:
            for r in range(2):
                for c in range(12): x=w*(.12+c*.066); d.rectangle([x,y+7+r*(u*.40),x+w*.048,y+7+r*(u*.40)+u*.28],fill=(12,13,15),outline=(96,102,110)); d.rectangle([x+3,y+7+r*u*.40,x+9,y+11+r*u*.40],fill=rnd.choice([(90,255,140),(255,190,60),(30,34,36)]))
        elif k==2:
            for r in range(5):
                for c in range(26): d.ellipse([w*(.12+c*.03),y+8+r*8,w*(.12+c*.03)+5,y+13+r*8],fill=(14,15,17))
        else: d.rectangle([w*.14,y+9,w*.60,y+u-13],fill=(6,26,34)); d.text((w*.16,y+6),"UPS 98%",font=F(9),fill=(90,240,190)); d.ellipse([w*.76,y+10,w*.76+u-26,y+u-16],fill=(30,120,60),outline=(170,176,182),width=3)
def m_books(im,d,w,h):
    im.paste((26,19,14,255),(0,0,w,h)); x=4; T=("ICE CORE","GEOLOGY","คู่มือช่าง","POLAR","เข็มทิศ","WEATHER","MAPS","นิยาย","MEDIC","RADIO")
    while x<w-24:
        b=rnd.randint(24,46); t=rnd.randint(int(h*.02),int(h*.26)); c=np.array(rnd.choice([(128,38,34),(34,62,98),(44,80,58),(168,138,78),(56,58,64),(96,66,104),(188,182,168),(172,88,36)])); q=np.zeros((h-t,b,3)); sh=np.sin(np.linspace(.35,2.8,b))[None,:,None]; q[:]=c*(.45+.62*sh); q*=1-.06*nr.rand(h-t,b,1); im.paste(Image.fromarray(np.uint8(np.clip(q,0,255))).convert('RGBA'),(x,t))
        gold=(222,196,128) if sum(c)<420 else (60,44,34)
        for f in (.07,.10,.86,.89): d.line([(x+2,t+(h-t)*f),(x+b-3,t+(h-t)*f)],fill=gold,width=2)
        l=Image.new('RGBA',(int((h-t)*.7),b)); ImageDraw.Draw(l).text((l.width/2,b/2),rnd.choice(T),font=F(min(b*.27,9.5)),fill=gold,anchor='mm'); im.alpha_composite(l.rotate(90,expand=True),(x,t+int((h-t)*.14))); x+=b+2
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
    n=noise(w,h,7); g=np.array((74,82,88))*(.94+.10*n[...,None]); im.paste(Image.fromarray(np.uint8(np.clip(g,0,255))).convert('RGBA')); d=ImageDraw.Draw(im); d.rounded_rectangle([4,4,w-5,h-5],12,outline=(124,134,140),width=3); d.rounded_rectangle([8,8,w-9,h-9],10,outline=(36,41,45),width=3)
    for q in ((18,18),(w-18,18),(18,h-18),(w-18,h-18)): d.ellipse([q[0]-6,q[1]-6,q[0]+6,q[1]+6],fill=(150,158,164),outline=(30,34,38)); d.line([(q[0]-4,q[1]-3),(q[0]+4,q[1]+3)],fill=(40,44,48),width=2)
    for i,t in enumerate(("BAR","°C","VOLT")):
        x=w*(.19+.31*i); r=w*.115; y=h*.10+r; d.ellipse([x-r-5,y-r-5,x+r+5,y+r+5],fill=(28,31,34),outline=(168,176,182),width=3); d.ellipse([x-r+3,y-r+3,x+r-3,y+r-3],fill=(18,22,26))
        for k in range(21):
            a=math.radians(140+k*13); l=.70 if k%5==0 else .82; d.line([(x+math.cos(a)*r*l,y+math.sin(a)*r*l),(x+math.cos(a)*r*.92,y+math.sin(a)*r*.92)],fill=(240,90,60) if k>16 else (232,238,240),width=3 if k%5==0 else 1)
        a=math.radians(140+rnd.uniform(70,190)); d.line([(x-math.cos(a)*r*.16,y-math.sin(a)*r*.16),(x+math.cos(a)*r*.78,y+math.sin(a)*r*.78)],fill=(255,120,40),width=4); d.ellipse([x-7,y-7,x+7,y+7],fill=(190,196,200)); d.text((x,y+r*.52),t,font=F(5.5),fill=(200,208,212),anchor='mm')
    for c in range(8): # breakers
        x=w*(.075+c*.110); y=h*.56; d.rounded_rectangle([x,y,x+w*.078,y+h*.17],4,fill=(22,25,28)); up=rnd.random()<.8; yy=y+h*(.015 if up else .085); d.rounded_rectangle([x+6,yy,x+w*.078-6,yy+h*.07],3,fill=(210,216,220) if up else (150,156,160)); d.line([(x+8,yy+h*.035),(x+w*.078-8,yy+h*.035)],fill=(120,126,130),width=2); d.ellipse([x+w*.039-5,y-16,x+w*.039+5,y-6],fill=(80,250,130) if up else (250,70,50))
    for c in range(8): # push buttons
        x=w*(.115+c*.110); y=h*.865; col=((200,48,38),(46,160,76),(46,160,76),(230,180,50),(52,58,64),(52,58,64),(60,120,200),(200,48,38))[c]; d.ellipse([x-19,y-19,x+19,y+19],fill=(150,158,164),outline=(30,34,38),width=2); d.ellipse([x-14,y-14,x+14,y+14],fill=col); d.ellipse([x-8,y-11,x+3,y-4],fill=tuple(min(255,v+70) for v in col))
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
    n=noise(w,h,7); g=np.array((38,50,46))*(.72+.55*n[...,None]); im.paste(Image.fromarray(np.uint8(np.clip(g,0,255))).convert('RGBA')); d=ImageDraw.Draw(im); ctext(d,w,h*.07,"เมนูวันนี้",F(18),(255,236,180)); d.line([(w*.2,h*.235),(w*.8,h*.235)],fill=(220,226,220),width=2)
    for i,(t,p) in enumerate((("ข้าวต้มปลา","06:30"),("แกงส้มแห้ง","12:00"),("กาแฟดำ","เหลือน้อย"),("ไข่ผง... อีกแล้ว","18:00"))): d.text((w*.08,h*(.29+.15*i)),t,font=F(11,False),fill=(236,240,236)); d.text((w*.93,h*(.31+.15*i)),p,font=F(7.5,False),fill=(255,206,130),anchor='rt')
    ctext(d,w,h*.90,"ล้างจานเองด้วย",F(7.5,False),(170,200,190))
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
A.save(R+'life/decor.webp',quality=90,exact=True); HD.save(R+'life/decor_hd.webp',quality=84,method=6,exact=True)
# grime: R broad stains, G streaks running down, B fine grain, tileable
N=512
def tn(fr,sd):
    r=np.random.RandomState(sd); f=np.fft.fft2(r.randn(N,N)); k=np.hypot(np.fft.fftfreq(N)*N,np.fft.fftfreq(N)[:,None]*N); g=np.real(np.fft.ifft2(f*np.exp(-((k-fr)/(fr*.8))**2))); g=(g-g.mean())/g.std(); return np.clip(.5+g*.2,0,1)
r=np.random.RandomState(9); f=np.fft.fft2(r.randn(N,N)); kx=np.abs(np.fft.fftfreq(N)*N); ky=np.abs(np.fft.fftfreq(N)[:,None]*N); st=np.real(np.fft.ifft2(f*np.exp(-(kx/40)**2-(ky/3)**2)*(kx>2))); st=np.clip(.5+st/st.std()*.2,0,1)
Image.fromarray(np.uint8(np.dstack([tn(4,1)*.6+tn(11,2)*.4,st,tn(90,3)])*255)).save(R+'life/grime.webp',quality=88)
