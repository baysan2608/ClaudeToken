"""Second pass over a book: local contrast in the heat (a picture of gas averages hot folds away), so cores are yellow and gaps are soot."""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as G
A=np.asarray(Image.open('bake/book3.png')).astype(np.float32)/255; o=A.copy()
for n in range(48):
    r,c=divmod(n,4); s=np.s_[r*85:(r+1)*85,c*256:(c+1)*256]; h,a=A[s][...,0],A[s][...,1]; f=n%16
    u=np.linspace(0,1,256)[None,:]
    loc=G(h*a,(4,6))/np.maximum(G(a,(4,6)),.05)
    k=np.interp(f,[0,5,9,13,15],[1.75,1.6,1.35,1.1,1.0])
    o[s][...,0]=np.clip(np.clip((h-.20)*k,0,1)+(h-loc)*1.15+.22*np.exp(-u*3.2)*(1-f/14),0,1)*np.clip(a*2,0,1)
Image.fromarray((o*255+.5).astype(np.uint8),'RGBA').save('bake/book.png')
