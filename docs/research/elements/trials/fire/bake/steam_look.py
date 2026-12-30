import numpy as np, sys
from PIL import Image
from scipy.ndimage import zoom
z=np.load(sys.argv[1]); h=float(z['h']); ims=[]
for f in range(1,16,2):
    S=z['S'][f].astype(np.float32); T=S
    d=np.clip(S,0,1.2)*6*h; # light from top right: shadow along z then x
    sh=np.exp(-1.6*np.cumsum(d[::-1],0)[::-1]); shx=np.exp(-1.2*np.cumsum(d[:,:,::-1],2)[:,:,::-1])
    A=1-np.exp(-d); tr=np.cumprod(np.concatenate([np.ones_like(A[:,:1]),1-A[:,:-1]],1),1); w=tr*A
    al=w.sum(1); l=(w*(0.55*shx+0.45*sh)).sum(1)/np.maximum(al,1e-3)
    c=(np.array([.34,.38,.44])*.9+np.array([1.5,1.25,1.])*.55*l[...,None]); bg=np.array([.10,.10,.12]); c=c*al[...,None]+bg*(1-al[...,None]); c=c/(1+c*.4)*1.3
    ims.append((np.clip(c,0,1)**(1/2.2)*255).astype(np.uint8)[::-1])
im=np.vstack([np.hstack(ims[:4]),np.hstack(ims[4:])]); Image.fromarray(im).resize((im.shape[1]*4,im.shape[0]*4),Image.BICUBIC).save(sys.argv[2])
