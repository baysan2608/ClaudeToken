"""Burning gas on Mantaflow's solver, driven straight from Python (no modifier, no scene). Writes <out>.npz: heat, soot, velocity per kept frame."""
import warm, manta as M, numpy as np, ctypes, sys, json, time
from scipy.ndimage import gaussian_filter
K=dict(kind='jet',nx=144,ny=60,nz=68,L=4.8,v0=46.0,v1=14.0,on=0.17,r=0.10,frames=20,dur=0.80,sub=10,cool=5.0,buoy=14.0,vort=0.35,seed=3,turb=0.35,ox=0.12,lam=1.7,guide=0.35,spread=0.17,oz=0.42)
K.update(json.loads(sys.argv[2]) if len(sys.argv)>2 else {})
class C: pass
k=C(); k.__dict__.update(K); rng=np.random.default_rng(k.seed)
M.setDebugLevel(0)
gs=M.vec3(k.nx,k.ny,k.nz); s=M.Solver(name='g',gridSize=gs,dim=3); s.timestep=1.0
h=k.L/k.nx
flags=s.create(M.FlagGrid); vel=s.create(M.MACGrid); pr=s.create(M.RealGrid); T=s.create(M.RealGrid); S=s.create(M.RealGrid); F=s.create(M.RealGrid)
flags.initDomain(boundaryWidth=1); flags.fillGrid(); M.setOpenBound(flags,1,'xXyYzZ',M.CellType_TypeOutflow|M.CellType_TypeEmpty)
def arr(g,c=1):
    p=g.getDataPointer(); p=int(p,16) if isinstance(p,str) else int(p)
    n=k.nx*k.ny*k.nz*c
    a=np.ctypeslib.as_array(ctypes.cast(p,ctypes.POINTER(ctypes.c_float)),(n,))
    return a.reshape((k.nz,k.ny,k.nx)+((c,) if c>1 else ()))
Z,Y,X=np.meshgrid((np.arange(k.nz)+.5)*h-k.L*k.nz/k.nx*k.oz,(np.arange(k.ny)+.5)*h-k.L*k.ny/k.nx*.5,(np.arange(k.nx)+.5)*h-(k.ox if k.kind=='jet' else k.L*.5),indexing='ij')
def noise(sig):
    n=gaussian_filter(rng.standard_normal((k.nz,k.ny,k.nx)).astype(np.float32),sig,mode='wrap'); return n/n.std()
N=[noise(sg) for sg in (2.0,2.0,2.0,3.5)]; W=[noise(2.5) for _ in range(6)]
dtf=k.dur/k.frames; dt=dtf/k.sub; out={'T':[],'S':[],'V':[],'t':[]}; t=0; t0=time.time()
for f in range(k.frames):
    for q in range(k.sub):
        a,b,v=arr(T),arr(S),arr(vel,3)
        roll=int(t*40/h*0.35)
        on=k.kind!='jet' or t<k.on
        if k.kind=='jet':
            m=np.clip((k.r*(1+0.35*np.roll(N[3],roll,2))-np.sqrt(Y*Y+Z*Z+(X/1.6)**2))/h+.5,0,1)
            if on:
                e=t/k.on; sp=(k.v0+(k.v1-k.v0)*e)*dt/h*(1-0.5*e)
                np.maximum(a,m*np.clip(1+0.25*np.roll(N[0],roll,2),0.5,1.2),out=a)
                w=m[...,None]; tv=np.stack([sp*(1+k.turb*.5*np.roll(N[0],roll,2)),sp*k.turb*np.roll(N[1],roll,2),sp*k.turb*np.roll(N[2],roll,2)],-1)
                v[:]=v*(1-w)+tv*w
        else:
            zz=Z; rr=np.sqrt(X*X+Y*Y); m=np.clip((k.r*(1+(0.3 if k.kind!='steam' else 0.7)*np.roll(N[3],int(t*30),0))-np.sqrt(rr**2+(zz*1.8)**2))/h+.5,0,1)
            fl=1+0.5*np.roll(np.roll(N[0],int(t*37),1),int(t*53),0)
            if k.kind=='steam':
                if t<k.on: b[:]=np.maximum(b,m*np.clip(fl,0,1.5)); a[:]=np.maximum(a,m); v[...,2]=v[...,2]*(1-m)+m*k.v0*dt/h; v[...,:2]+=(m*0.25*k.v0*dt/h)[...,None]*np.stack([N[1],N[2]],-1)
            else:
                np.maximum(a,m*np.clip(fl,0.3,1.2),out=a); v[...,2]=v[...,2]*(1-m)+m*k.v0*dt/h
        # small gusts while it burns; cooling by radiation, soot where it has cooled
        if True:
            g=np.clip(a if k.kind!='steam' else b,0,1)*k.turb*2.2*dt/h
            jj=int(t*90)
            for c in range(3): v[...,c]+=g*(np.roll(W[c],jj,2)+0.7*np.roll(W[c+3],-jj,1))*3.0
        if k.kind=='jet':      # the throw itself is guided: a round jet that slows down along its way; what tears it is simulated
            xx=np.maximum(X,0); U=k.v0*np.exp(-xx/k.lam)*(1.0 if t<k.on else np.exp(-(t-k.on)*9))
            xf=k.lam*np.log(1+k.v0*t/k.lam); b0=0.09+k.spread*xx
            wid=np.exp(-((Y*Y+Z*Z)/(b0*b0)))*np.clip((xf-X)/0.25,0,1)*(X>-0.05); wn=(k.guide*wid)[...,None]*(1.0 if t<k.on else 0.35)
            tg=np.stack([U*(0.75+0.5*wid)*dt/h, np.zeros_like(U), np.zeros_like(U)],-1)
            v[...,0]+=wn[...,0]*(tg[...,0]*(1+0.3*np.roll(N[3],roll,2))-v[...,0])
        old=a.copy(); a-=dt*k.cool*(0.22*a+0.9*a**3); np.clip(a,0,1.3,out=a)
        if k.kind!='steam': b+=np.clip((old-a)*1.0,0,1)*np.clip(1.4-a*1.4,0,1); b*=1-dt*0.8
        else: b*=1-dt*0.7
        a[a<0.004]=0
        v[...,2]+=k.buoy*np.clip(a,0,1)*dt*dt/h
        for g in (T,S): M.advectSemiLagrange(flags=flags,vel=vel,grid=g,order=2,clampMode=2)
        M.advectSemiLagrange(flags=flags,vel=vel,grid=vel,order=2)
        M.vorticityConfinement(vel=vel,flags=flags,strength=k.vort*0.3)
        M.setWallBcs(flags=flags,vel=vel); M.solvePressure(flags=flags,vel=vel,pressure=pr,cgAccuracy=2e-3)
        t+=dt
    out['T'].append(arr(T).astype(np.float16)); out['S'].append(arr(S).astype(np.float16)); out['V'].append((arr(vel,3)*h/dt).astype(np.float16)); out['t'].append(t)
    print(f,round(time.time()-t0),float(arr(T).max()),flush=True)
np.savez(sys.argv[1],T=out['T'],S=out['S'],V=out['V'],t=out['t'],h=h,x0=X[0,0,0],z0=Z[0,0,0],y0=Y[0,0,0])
import os; os._exit(0)
