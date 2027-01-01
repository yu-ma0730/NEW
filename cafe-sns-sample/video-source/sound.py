# 曲も効果音も計算で作るオリジナル音源（著作権の心配がない）
import math,random,struct,sys,wave
R=44100;N=R*15;b=[0.0]*N;random.seed(1)
def note(t,f,v,d=.6,decay=6,h=(1,.35,.12)):
    s=int(t*R)
    for i in range(min(int(d*R),N-s)):
        x=i/R;b[s+i]+=v*min(1,x*200)*math.exp(-decay*x)*min(1,(d-x)*50)*sum(a*math.sin(2*math.pi*f*(k+1)*x) for k,a in enumerate(h))
m=lambda n:440*2**((n-69)/12)
ch=[(53,(69,72,76)),(52,(67,71,74)),(50,(65,69,72)),(48,(64,67,71))]
for bar in range(8):
    root,tri=ch[bar%4];t=bar*2
    if t>=15:break
    for o,n in((0,root),(1,root+7)):
        note(t+o,m(n),.2,.8,3.5,(1,.2))
    for k in range(4):
        u=t+.5*k
        if u+.25<14.6:
            note(u+.25,m(tri[k%3]),.10);note(u+.25,m(tri[(k+1)%3]),.07)
        if u<14.6:
            s=int(u*R)
            for i in range(1800): b[s+i]+=.035*random.uniform(-1,1)*math.exp(-i/350)
for t,n in((0.5,81),(1.5,84),(3,83),(4.5,79),(6.5,81),(8,77),(9.5,79),(11,83),(12.5,84),(13.5,88)): note(t,m(n),.11,1.2,3.5,(1,.1))
def slide(t,f0,f1,d,v):
    p=0;s=int(t*R)
    for i in range(int(d*R)):
        x=i/R/d;p+=2*math.pi*(f0+(f1-f0)*x)/R;b[s+i]+=v*math.sin(p)*math.sin(math.pi*x)
slide(.34,260,95,.22,.4);slide(.6,130,190,.16,.16)
for t in(2.5,6,9,12): slide(t,300,900,.16,.13)
pk=max(map(abs,b))
w=wave.open(sys.argv[1],"wb");w.setnchannels(1);w.setsampwidth(2);w.setframerate(R)
w.writeframes(b"".join(struct.pack("<h",int(x/pk*.8*32767*min(1,(N-i)/(R*.4)))) for i,x in enumerate(b)));w.close()
