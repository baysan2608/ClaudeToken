import numpy as np, ctypes, sys, json
from PIL import Image
L=ctypes.CDLL('./live.so'); fp=np.ctypeslib.ndpointer('f4'); F=ctypes.c_float
L.step.argtypes=[ctypes.c_int,fp,fp,fp,fp]+[F]*13
P=dict(vol=.036,wide=.16,wild=.12,N=2048,h=.058,rho0=4.6,ks=.020,kn=.024,visc=.10,pull=420,drag=15,swirl=1.1,steps=3,rs=.062,th=.014,edge=.012,span=.62,gain=.030,soft=.012,sharp=1.0)
P.update(json.loads(sys.argv[1]) if len(sys.argv)>1 else {}); out=sys.argv[2] if len(sys.argv)>2 else 'p.jpg'; T=[.55,.9,1.3,1.9,2.1,2.42,2.6,2.9]
K=np.array([[-1.5,.05,.25,0],[-1.05,.55,.35,.30],[-.62,1.30,.10,.60],[-.15,1.72,-.55,.90],[.62,1.40,-.28,1.15],[.50,.95,.50,1.42],[-.35,.95,.62,1.70],[-.68,1.35,-.05,1.95],[-.05,1.75,-.35,2.15],[.80,1.45,.05,2.32],[1.9,1.3,.1,2.5],[3.4,1.1,.1,2.75]])
def lead(t):
    i=0
    while i<len(K)-2 and t>K[i+1,3]: i+=1
    a,b,c,d=K[max(i-1,0),:3],K[i,:3],K[i+1,:3],K[min(i+2,len(K)-1),:3]; u=min(max((t-K[i,3])/(K[i+1,3]-K[i,3]),0),1)
    return .5*(2*b+(c-a)*u+(2*a-5*b+4*c-d)*u*u+(3*b-a-3*c+d)*u**3)
def spine(t):
    s=P['span']; p=np.array([lead(max(t-s*(1-i/15),0)) for i in range(16)]); l=np.linalg.norm(np.diff(p,axis=0),axis=1).sum(); r=np.clip(np.sqrt(P['vol']/(np.pi*max(l,.12))),.03,.2)
    v=np.array([(lead(max(t-s*(1-i/15),0)+.01)-lead(max(max(t-s*(1-i/15),0)-.01,0)))/.02 for i in range(16)]); u=np.arange(16)/15
    return np.c_[p,r*(.55+.8*u**1.3)].astype('f4'),np.c_[v,np.ones(16)].astype('f4')
n=P['N']; rng=np.random.default_rng(3); p=np.zeros((n,4),'f4'); p[:,0]=-1.5+rng.uniform(-.22,.22,n); p[:,1]=rng.uniform(.01,.09,n); p[:,2]=.25+rng.uniform(-.16,.16,n); p[:,3]=(np.arange(n)*.61803)%1; v=np.zeros((n,4),'f4')
W,H=1280,592; bg=np.asarray(Image.open('bg.png').convert('RGB').resize((W,H)),'f4')/255; bg=bg**2.2
eye=np.array([0.9,2.1,7.]); tgt=np.array([.35,1.05,0]); fz=tgt-eye; fz/=np.linalg.norm(fz); rt=np.cross(fz,[0,1,0]); rt/=np.linalg.norm(rt); up=np.cross(rt,fz); f=1/np.tan(np.radians(22))
def proj(q): d=q-eye; z=d@fz; return (d@rt)*f/z*H/2+W/2,H/2-(d@up)*f/z*H/2,z
sun=np.array([.55,.62,.56]); sun/=np.linalg.norm(sun); sv=np.array([sun@rt,sun@up,-(sun@fz)]); upv=np.array([rt[1],up[1],-fz[1]])
def smooth(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def draw():
    x,y,z=proj(p[:,:3]); vx=v[:,0]*rt[0]+v[:,1]*rt[1]+v[:,2]*rt[2]; vy=-(v[:,:3]@up); fld=np.zeros((H,W,4),'f4'); dn=np.frombuffer((ctypes.c_float*n).in_dll(L,'r1'),'f4'); sc=.34+.66*smooth(.15,1.9,dn); R=P['rs']*sc*f/z*H/2
    for i in range(n):
        s=np.hypot(vx[i],vy[i])+1e-5; dx,dy=vx[i]/s,vy[i]/s; st=1+min(s*.07,.9); r=R[i]*st+1; x0,x1,y0,y1=int(max(x[i]-r,0)),int(min(x[i]+r+1,W)),int(max(y[i]-r,0)),int(min(y[i]+r+1,H))
        if x1<=x0 or y1<=y0: continue
        X,Y=np.meshgrid(np.arange(x0,x1)-x[i],np.arange(y0,y1)-y[i]); a=(X*dx+Y*dy)/(R[i]*st); b=(-X*dy+Y*dx)/(R[i]/np.sqrt(st)); w=np.clip(1-a*a-b*b,0,1)**2
        fld[y0:y1,x0:x1]+=w[...,None]*np.array([P['th']*(.5+.5*sc[i])*1.0,z[i],v[i,3],1],'f4')
    t=fld[...,0]; A=fld[...,3]+1e-9; hg=np.maximum(t-P['edge'],0); Z=fld[...,1]/A; pm=f/np.maximum(Z,1)*H/2
    gx=np.gradient(t,axis=1)*pm*.5; gy=np.gradient(t,axis=0)*pm*.5; k=1+P['gain']/(hg+P['soft']); N=np.stack([-gx*k,gy*k,np.ones_like(t)*P['sharp']],-1); N/=np.linalg.norm(N,axis=-1,keepdims=True)
    vv=np.array([0,0,1.]); nv=np.clip(N@vv,0,1); fr=.02+.98*(1-nv)**5; r=2*nv[...,None]*N-vv; ry=r@upv; th=hg*.9; tr=np.exp(-np.array([5.2,1.5,.75])*th[...,None])
    off=-N[...,:2]*(.10+.55*th[...,None])*np.clip(4/np.maximum(Z,1),.2,1)[...,None]*H*[1,-1]; yy,xx=np.mgrid[:H,:W]; b=bg[np.clip(yy+off[...,1],0,H-1).astype(int),np.clip(xx+off[...,0],0,W-1).astype(int)]
    sky=np.array([.56,.50,.44])+(np.array([.36,.48,.66])-np.array([.56,.50,.44]))*smooth(-.1,.5,ry)[...,None]; sky=sky*(.45+.8*smooth(-.4,.4,ry))[...,None]
    hh=sv+vv; hh=hh/np.linalg.norm(hh); nh=np.clip(N@hh,0,1); sp=nh**420*14+nh**60*.35; bk=np.clip(-(N@sv)*.5+.5,0,1); sn=np.array([1.7,1.45,1.15])
    c=b*tr*(1-fr)[...,None]+np.array([.02,.105,.13])*sn*(1-tr)*(.55+1.2*bk*bk)[...,None]+sky*fr[...,None]+sn*sp[...,None]
    fo=smooth(3.5,9,fld[...,2]/A)*(1-smooth(.014,.05,t))*.75; wh=np.array([.86,.9,.92])*(.36+.42*sn*np.clip((N@sv)*.5+.5,0,1)[...,None]); c=c+(wh-c)*fo[...,None]
    a=smooth(P['edge'],P['edge']*1.35,t)[...,None]; im=bg*(1-a)+c*a; return Image.fromarray((np.clip(im,0,1)**(1/2.2)*255).astype('u1'))
ims=[]; t=0; k=0
while k<len(T):
    t+=1/60; s,w=spine(t); q=np.clip((t-2.35)/.15,0,1); hold=1-q*q*(3-2*q)
    for _ in range(P['steps']): L.step(n,p,v,s,w,hold,1/60/P['steps'],P['h'],P['rho0'],.19,P['ks'],P['kn'],P['visc'],P['pull'],P['drag'],P['swirl'],P['wide'],P['wild'])
    if t>=T[k]: ims.append(draw()); k+=1
S=Image.new('RGB',(1280,1184))
for i,m in enumerate(ims): S.paste(m.crop((330,120,970,416)),((i%2)*640,(i//2)*296))
S.save(out,quality=90)
