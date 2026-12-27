# The score of the opening: written and synthesised here, no recording of anybody else.
import sys, json, numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
from scipy.io import wavfile
o=sys.argv[1]; R=48000; r=json.load(open(o+'/roteiro.json',encoding='utf-8')); X=r['passagem']
at=[];t=0
for c in r['cenas']: at.append(t); t+=c['fim']-X
T=t+X; N=int((T+2)*R); rng=np.random.default_rng(7)
dry=np.zeros((N,2)); wet=np.zeros((N,2))
def hz(m): return 440*2**((m-69)/12)
def lp(x,f,n=2): return sosfilt(butter(n,f,fs=R,output='sos'),x)
def bp(x,a,b): return sosfilt(butter(2,[a,b],'band',fs=R,output='sos'),x)
def env(n,a,d): e=np.ones(n); a=min(int(a*R),n); d=min(int(d*R),n); e[:a]*=np.sin(np.linspace(0,np.pi/2,a))**2; e[n-d:]*=np.cos(np.linspace(0,np.pi/2,d))**2; return e
def put(x,t0,g=1,pan=0,rev=.5):
    i=int(max(0,t0)*R); x=x[:max(0,N-i)]; l,q=np.cos((pan+1)*np.pi/4),np.sin((pan+1)*np.pi/4); s=np.stack([x*l,x*q],1)*g
    dry[i:i+len(x)]+=s*(1-rev*.6); wet[i:i+len(x)]+=s*rev
def strings(notes,t0,d,g=.1,a=1.4,rel=1.6,bright=1500,swell=None):
    n=int((d+rel)*R); tt=np.arange(n)/R
    for k,m in enumerate(notes):
        s=np.zeros(n)
        for v in range(6):
            f=hz(m)*2**(rng.normal(0,5)/1200)*(1+.0025*np.sin(2*np.pi*(4.6+rng.random())*tt+rng.random()*6)); p=np.cumsum(f)/R+rng.random(); s+=2*(p%1)-1
        s=lp(s/6,min(bright,hz(m)*7),2); e=env(n,a,rel)
        if swell: e*=np.interp(tt/d,[0,1],swell)
        put(s*e,t0,g,(k/(max(1,len(notes)-1))*2-1)*.55,.62)
def choir(notes,t0,d,g=.08,a=1.8,rel=2.2):
    n=int((d+rel)*R); tt=np.arange(n)/R
    for k,m in enumerate(notes):
        s=np.zeros(n)
        for v in range(5):
            f=hz(m)*2**(rng.normal(0,8)/1200)*(1+.004*np.sin(2*np.pi*(5+rng.random()*.8)*tt+rng.random()*6)); p=np.cumsum(f)/R+rng.random(); s+=2*(p%1)-1
        s=(bp(s,480,820)*1.2+bp(s,950,1250)*.7+bp(s,2500,2900)*.16+lp(s,300)*.35)/5
        put(s*env(n,a,rel),t0,g*2.2,(k/(max(1,len(notes)-1))*2-1)*.7,.8)
def pluck(m,t0,g=.3,pan=0,d=2.6,soft=.5):
    f=hz(m); L=int(R/f); n=int(d*R); b=lp(rng.uniform(-1,1,L),2200+2600*soft,1); y=np.zeros(n+L); y[:L]=b/np.max(np.abs(b))
    for i in range(L,n,L):
        k=min(L,n+L-i); a=y[i-L:i-L+k]; q=np.empty(k); q[1:]=(a[1:]*(.5+soft*.2)+a[:-1]*(.5-soft*.2)); q[0]=a[0]*(.5+soft*.2)+y[i-L-1]*(.5-soft*.2) if i>L else a[0]; y[i:i+k]=q*.9965
    x=y[:n]*np.exp(-np.arange(n)/R*1.3); body=bp(x,160,420)*.8; put(x*.7+body,t0,g,pan,.45)
def ney(line,t0,g=.12,pan=.1):
    d=sum(x[1] for x in line)+.4; n=int(d*R); f=np.zeros(n); e=np.zeros(n); i=0
    for m,l in line:
        k=int(l*R); f[i:i+k]=hz(m) if m else 0; e[i:i+k]=env(k,.09,.13) if m else 0; i+=k
    last=hz(line[0][0]); f=np.where(f==0,last,f); f=lp(np.concatenate([np.full(R,f[0]),f]),9,1)[R:]
    tt=np.arange(n)/R; f=f*(1+.006*np.sin(2*np.pi*5.1*tt)*np.clip(tt*1.2,0,1)); p=2*np.pi*np.cumsum(f)/R
    breath=bp(rng.normal(0,1,n),900,4200)*.055; s=np.sin(p)+.32*np.sin(2*p+.4)+.12*np.sin(3*p)+.05*np.sin(4*p)+breath
    e=lp(e,14,1); put(s*e*(1+.1*np.sin(2*np.pi*4.7*tt)),t0,g,pan,.75)
def drum(t0,g=.5,low=62,pan=0):
    n=int(1.1*R); tt=np.arange(n)/R; f=low*(1+.7*np.exp(-tt*34)); x=np.sin(2*np.pi*np.cumsum(f)/R)*np.exp(-tt*5.2)+lp(rng.normal(0,1,n),900)*np.exp(-tt*42)*.5; put(x,t0,g,pan,.4)
def tap(t0,g=.1,pan=.3):
    n=int(.25*R); tt=np.arange(n)/R; put(bp(rng.normal(0,1,n),700,2600)*np.exp(-tt*38),t0,g,pan,.4)
def drone(m,t0,d,g=.12):
    n=int(d*R); tt=np.arange(n)/R; s=sum(np.sin(2*np.pi*hz(m)*h*(1+rng.normal(0,.0006))*tt+rng.random()*6)/h**1.25 for h in range(1,7)); put(s*env(n,2.2,2.6)*(1+.12*np.sin(2*np.pi*.17*tt)),t0,g,0,.4)
A,B,C,D,E,F=at
# I: the night. One star, one voice.
drone(38,A,9.5,.13); drone(45,A+1,8.5,.06)
strings([69,74,76],A+.3,6.6,.035,3,2,2600); ney([(74,1.1),(76,.45),(77,.95),(76,.5),(74,.5),(69,1.7)],A+2.2,.10)
# II: the manger. A cradle song on few strings.
strings([50,57,62,65],B,3.4,.055,1.2,1.4); strings([46,58,62,65],B+3.2,3.7,.06,1,1.6)
for i,m in enumerate([62,69,74,77,74,69, 62,70,74,77,74,70, 65,69]): pluck(m,B+.25+i*.48,.20,-.25+.1*(i%5),2.4,.25)
# III: the workshop in Nazareth. A steady hand.
strings([48,55,60,64],C,3.6,.05,.8,1.2); strings([50,57,62,66],C+3.6,4.0,.065,.8,1.4)
for i,m in enumerate([60,None,67,64,60,67,72,None, 62,None,69,66,62,69,74,78]):
    if m: pluck(m,C+.2+i*.455,.30,.2,2,.55)
for i in range(8): drum(C+.2+i*.91,.20,74); tap(C+.65+i*.91,.055)
# IV: the Jordan. It holds its breath under the water, and the sky opens.
strings([50,57,60,65],D,3.7,.07,.9,.5,1500,[.5,1.25]); drone(38,D,4.0,.1)
u=D+4.35
drum(u,.75,52); strings([50,57,62,66,69,74],u,5.0,.085,.35,1.9,2600,[.8,1.15]); choir([62,66,69,74],u+.1,4.6,.075,.7,2)
# V: the desert. Forty days.
drone(38,E,9.2,.15); strings([51,58],E+2.4,3.2,.045,1.8,2,900); ney([(69,1.2),(70,.5),(69,.4),(67,.5),(65,1.0),(63,.6),(62,2.0)],E+.9,.11,-.1)
for q in [.4,3.9,7.2]: drum(E+q,.32,48)
# VI: Galilee. The theme, and up into the clouds.
prog=[([50,57,62,66],2.0),([55,59,62,67],2.0),([57,61,64,69],2.0),([59,62,66,71],2.0),([55,59,62,67],2.0),([57,62,64,69],1.7),([50,57,62,66,74],3.6)]
q=F
for i,(c,d) in enumerate(prog): strings(c,q,d,.055+.007*i,.45,1.3 if i<6 else 3.0,1700+230*i); q+=d
choir([62,66,69],F+8,3.6,.05,1.4,1.6); choir([62,69,74,78],F+11.6,3.2,.075,1.1,3)
mel=[(74,.5),(76,.5),(78,1.0),(76,.5),(74,.5),(79,1.0),(78,.5),(76,.5),(76,1.0),(73,1.0),(74,2.0)]
q=F+.1
for m,d in mel: pluck(m-12,q,.26,.15,2.6,.5); q+=d
ney([(86-12,1),(88-12,.5),(90-12,1.5),(93-12,1.2),(91-12,.8),(90-12,2.4)],F+8.1,.10)
for i in range(13): drum(F+.1+i,.26+.02*i,60); tap(F+.6+i,.05+.003*i)
drum(F+11.7,.8,50)
ir=int(3.6*R); tt=np.arange(ir)/R; h=np.stack([lp(rng.normal(0,1,ir),5200,1)*np.exp(-tt*1.75) for _ in 'lr'],1); h[:int(.018*R)]=0; h/=np.sqrt((h**2).sum(0))
rev=np.stack([fftconvolve(wet[:,k],h[:,k])[:N] for k in (0,1)],1)
m=dry+rev*.85; m=np.stack([sosfilt(butter(2,32,'high',fs=R,output='sos'),m[:,k]) for k in (0,1)],1)
m/=np.max(np.abs(m)); m=np.tanh(m*1.5)/np.tanh(1.5); m*=.8
wavfile.write(o+'/trilha.wav',R,(m[:int(T*R)]*32767).astype(np.int16)); print('duração %.2f s, cenas em'%T,[round(x,2) for x in at])
