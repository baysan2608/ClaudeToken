import numpy as np
from PIL import Image
from scipy.ndimage import zoom, map_coordinates
import sys; sys.path.insert(0,'bake')
from project import C
W,H=1280,592; z=np.load('bake/s2.npz'); h=float(z['h']); B,P,fov=C; f=1/np.tan(np.radians(fov)/2)
bg=np.asarray(Image.open('now_kiln/flare_r_0.25.jpg').convert('RGB')).astype(np.float32)
at=np.array((1.35,0.0,3.6)); o=(at-P)@B; up=np.array([0,1,0])@B
sc=1.35*H/2*f/-o[2]; cx=W/2+o[0]*sc; cy=H/2-o[1]*sc; out=[]
for fr in (4,8,12):
    S=z['S'][fr].astype(np.float32); e=np.ones(S.shape[1]); e=np.clip(np.minimum(np.arange(S.shape[2])+.5,S.shape[2]-np.arange(S.shape[2])-.5)/9,0,1); S=S*e[None,None,:]*e[None,:,None]
    d=np.clip(S,0,1.2)*15*h
    lit=.5*np.exp(-1.6*np.cumsum(d[:,:,::-1],2)[:,:,::-1])+.5*np.exp(-1.6*np.cumsum(d[::-1],0)[::-1])
    A=1-np.exp(-d); tr=np.cumprod(np.concatenate([np.ones_like(A[:,:1]),1-A[:,:-1]],1),1); w=tr*A; al=w.sum(1); l=(w*lit).sum(1)/np.maximum(al,1e-3)
    im=bg.copy(); nz,nx=al.shape; pw=nx*h*sc
    ys,xs=np.mgrid[0:H,0:W]; u=(xs-cx)/sc/h+nx/2; v=(cy-ys)/sc/h+.12*nz*0
    a=map_coordinates(al,[v,u],order=3,cval=0); L=map_coordinates(l,[v,u],order=1,cval=0); a=np.clip(a,0,1)*np.clip(v/6,0,1)
    c=np.array([62,72,88])+np.array([150,150,150])*np.clip(L,0,1)[...,None]
    im=im*(1-a[...,None]*.92)+c*a[...,None]*.92; Image.fromarray(np.clip(im,0,255).astype(np.uint8)).save(f'projected_steam_{fr:02d}.jpg',quality=92); out.append(Image.fromarray(np.clip(im,0,255).astype(np.uint8)))
s=Image.new('RGB',(1920,480)); s.paste(Image.open('/home/user/ClaudeToken/build/scratch/rl/ember/frame_035.jpg').crop((300,230,740,560)).resize((640,480)),(0,0))
for i,x in enumerate(out[:2]): s.paste(x.crop((560,200,1000,530)).resize((640,480),Image.LANCZOS),((i+1)*640,0))
s.save('pair_steam_projected.jpg',quality=92)
