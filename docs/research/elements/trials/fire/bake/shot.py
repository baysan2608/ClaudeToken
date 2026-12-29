import numpy as np, sys
from PIL import Image
from scipy.ndimage import affine_transform, zoom
def ramp(t):
    p=[(0,(0.02,.016,.013)),(.18,(.05,.02,.012)),(.32,(.30,.03,.002)),(.5,(.80,.10,.004)),(.68,(1.15,.30,.012)),(.85,(1.45,.75,.09)),(1.0,(1.8,1.35,.45))]
    x=[a for a,_ in p]; return np.stack([np.interp(t,x,[c[i] for _,c in p]) for i in range(3)],-1)
def view(T,S,h,th,ka=9.0,ks=1.6,V=None):
    """orthographic picture of the gas, th degrees between the eye and the axis (x); front to back. returns heat, alpha"""
    if th<89.5:     # shear-rotate about z: x' along the picture
        a=np.radians(90-th); n=T.shape[2]; ny=T.shape[1]
        N=int(n*np.cos(a)+ny*np.sin(a)); D=int(n*np.sin(a)+ny*np.cos(a))
        R=np.array([[1,0,0],[0,np.cos(a),np.sin(a)],[0,-np.sin(a),np.cos(a)]]);  # (z,y,x) from (z,d,x')
        R=np.array([[1,0,0],[0,np.cos(a),np.sin(a)],[0,-np.sin(a),np.cos(a)]])
        c=np.array([0,(ny-1)/2,(n-1)/2]); o=np.array([0,(D-1)/2,(N-1)/2]); off=c-R@o
        f=lambda A: affine_transform(A.astype(np.float32),R,off,(T.shape[0],D,N),order=1)
        T,S=f(T),f(S); V=None if V is None else np.stack([f(V[...,i]) for i in range(3)],-1)
    T=T.astype(np.float32); S=S.astype(np.float32)
    fl=np.clip((T-.10)/.25,0,1)*ka*h; sm=np.clip(S,0,1)*ks*h
    d=fl+sm; A=1-np.exp(-d); tr=np.cumprod(np.concatenate([np.ones_like(A[:,:1]),1-A[:,:-1]],1),1)
    w=tr*A; al=w.sum(1); src=T*fl/np.maximum(d,1e-6)
    he=(w*src).sum(1)/np.maximum(al,1e-4)
    mv=None if V is None else (w[...,None]*V).sum(1)/np.maximum(al,1e-3)[...,None]
    return he,al,mv
if __name__=='__main__':
    z=np.load(sys.argv[1]); th=[float(x) for x in sys.argv[2].split(',')]; fr=[int(x) for x in sys.argv[3].split(',')]
    rows=[]
    for a in th:
        ims=[]
        for i in fr:
            he,al,_=view(z['T'][i],z['S'][i],float(z['h']),a)
            bg=np.full(he.shape+(3,),(.30,.25,.19)); c=ramp(np.clip(he,0,1)); c=c*al[...,None]+bg*(1-al[...,None]); c=c/(1+c*0.35)*1.25
            ims.append((np.clip(c,0,1)**(1/2.2)*255).astype(np.uint8)[::-1])
        w=3
        while len(ims)%w: ims.append(ims[-1]*0)
        rows.append(np.vstack([np.hstack(ims[j:j+w]) for j in range(0,len(ims),w)]))
    W=max(r.shape[1] for r in rows); rows=[np.pad(r,((0,4),(0,W-r.shape[1]),(0,0))) for r in rows]
    im=Image.fromarray(np.vstack(rows)); k=min(1500/im.width,1500/im.height); im.resize((int(im.width*k),int(im.height*k)),Image.BICUBIC).save(sys.argv[4],quality=92)
