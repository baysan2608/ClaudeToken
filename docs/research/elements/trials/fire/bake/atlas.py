"""npz -> flip-book atlas: cells of one jet seen from 90, 45 and 22 degrees. R heat, G cover (flame + soot), BA motion (cells per frame, 0.5 = none)."""
import numpy as np, sys
from PIL import Image
from scipy.ndimage import map_coordinates, zoom
def book(npz,frames,angles,cw,ch,s0,s1,z0,z1,ka,ks,mvmax=0.25,up=2,gain=None):
    z=np.load(npz); h=float(z['h']); x0,y0,zz0=float(z['x0']),float(z['y0']),float(z['z0']); dt=float(z['t'][1]-z['t'][0]); cells=[]
    for th in angles:
        a=np.radians(90-th); ca,sa=np.cos(a),np.sin(a)
        for f in frames:
            T=z['T'][f].astype(np.float32); S=z['S'][f].astype(np.float32); V=z['V'][f].astype(np.float32); nz,ny,nx=T.shape
            W,H=cw*up,ch*up
            s=(s0+(np.arange(W)+.5)/W*(s1-s0)); zz=(z1-(np.arange(H)+.5)/H*(z1-z0))
            R=abs(y0)*ca+0*sa; xr=(s1-s0)
            # ray through (s on the axis) along (y,x)=(ca,sa): only where the gas can be, |y|<=|y0|
            m=int(2*abs(y0)/max(ca,0.3)/h/1.0); yy=np.linspace(-abs(y0),abs(y0),max(m,ny))
            ds=(yy[1]-yy[0])/max(ca,1e-3)
            YY=yy[None,:,None]; XX=s[None,None,:]+YY*sa/ca; ZZ=zz[:,None,None]
            sh=(H,len(yy),W); c=[np.broadcast_to((ZZ-zz0)/h,sh),np.broadcast_to((YY-y0)/h,sh),np.broadcast_to((XX-x0)/h,sh)]
            q=lambda A: map_coordinates(A,c,order=1,mode='constant')
            t,sm=q(T),q(S)
            g=1.0 if gain is None else gain[f]
            fl=np.clip((t*g-.12)/.22,0,1)*ka*ds; so=np.clip(sm,0,1.2)*ks*ds; d=fl+so
            A=1-np.exp(-d); tr=np.cumprod(np.concatenate([np.ones_like(A[:,:1]),1-A[:,:-1]],1),1); w=tr*A; al=w.sum(1)
            he=(w*np.clip(t*g,0,1.1)*fl/np.maximum(d,1e-6)).sum(1)/np.maximum(al,1e-3)
            vx,vy,vz=q(V[...,0]),q(V[...,1]),q(V[...,2]); aw=np.maximum(al,1e-3)
            mu=((w*(vx-vy*sa/ca)).sum(1)/aw)*dt/(s1-s0); mv=-((w*vz).sum(1)/aw)*dt/(z1-z0)
            im=np.stack([he*(al>0.004),al,mu/mvmax*al,mv/mvmax*al],-1).reshape(ch,up,cw,up,4).mean((1,3))
            al2=np.maximum(im[...,1:2],1e-3); im[...,2:]=np.clip(im[...,2:]/al2,-1,1)*.5+.5
            im[im[...,1]<0.01]=[0,0,.5,.5]
            # nothing reaches the edge of its cell
            e=np.minimum(np.clip(np.minimum(np.arange(cw)+.5,cw-np.arange(cw)-.5)/6,0,1)[None,:],np.clip(np.minimum(np.arange(ch)+.5,ch-np.arange(ch)-.5)/5,0,1)[:,None])
            im[...,1]*=e; cells.append(im)
        print('view',th,flush=True)
    return cells
def pack(cells,cols,rows,out):
    ch,cw=cells[0].shape[:2]; A=np.zeros((rows*ch,cols*cw,4)); A[...,2:]=.5
    for i,c in enumerate(cells): r,k=divmod(i,cols); A[r*ch:(r+1)*ch,k*cw:(k+1)*cw]=c
    Image.fromarray((np.clip(A,0,1)*255+.5).astype(np.uint8),'RGBA').save(out); print(out,A.shape)
if __name__=='__main__':
    z=np.load(sys.argv[1]); mx=[float(t.max()) for t in z['T']]; print([round(x,2) for x in mx])
    g=[min(1.0/max(np.percentile(t[t>0.03],97) if (t>0.03).any() else 1,0.05),9.0) for t in z['T']]; print([round(x,2) for x in g])
    env=np.interp(np.arange(len(mx)),[0,5,8,11,16],[1.0,.95,.80,.52,.16]); g=[a*b for a,b in zip(g,env)]
    pack(book(sys.argv[1],list(range(1,17)),[90,45,22],256,85,-0.35,4.75,-0.80,0.90,12.0,3.0,gain=g),4,12,sys.argv[2])
