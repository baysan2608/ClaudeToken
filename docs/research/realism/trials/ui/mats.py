import numpy as np
from PIL import Image
OUT='/home/user/wt/rl_ui/game/ui/art/'
N=512; rng=np.random.default_rng(3)
fx=np.fft.fftfreq(N)[None,:]*N; fy=np.fft.fftfreq(N)[:,None]*N
def field(ax,ay,p,seed,lo=1):
    r=np.random.default_rng(seed); f=np.hypot(fx*ax,fy*ay); f[0,0]=1
    a=f**-p; a[f<lo]=0; a[0,0]=0
    z=np.fft.ifft2(np.fft.fft2(r.standard_normal((N,N)))*a).real; return z/z.std()
# slate: cleft sheets (terraces of a smooth field), fine grain, a few hairline veins
b=field(2.6,1,2.0,1,2); t=b*1.25; terr=np.floor(t)+np.clip((t-np.floor(t))*7-6,0,1)
grain=field(1,1.6,0.8,2,6)
h=terr*1.0+0.5*b+grain*0.12
gy=(np.roll(h,-1,0)-np.roll(h,1,0))/2; gx=(np.roll(h,-1,1)-np.roll(h,1,1))/2
k=0.30; nz=1/np.sqrt(1+(k*gx)**2+(k*gy)**2); d=np.clip((-(-0.45)*-1*0+ (k*gx)*0.45+(k*gy)*0.72+0.62)*nz,0,1.4)
lum=d/d.mean()*(1+0.05*field(1,1,1.6,5,1))
vein=np.exp(-(np.abs(field(1,1,1.5,9,1))/0.012)**2)*0.10
col=np.stack([lum*0.985,lum,lum*1.035],-1)*0.66+vein[...,None]*np.array([1,.86,.6])
Image.fromarray((np.clip(col,0,1)*255).astype('uint8')).save(OUT+'slate.png')
# brushed, handled bronze: long scratches, dark patina in the pits
br=field(1,0.05,0.35,11,1); pit=field(1,1,1.5,12,2)
l=1+0.045*br+0.035*pit; p=np.clip((-pit-1.0)*0.5,0,1)*0.12
c=np.array([.74,.735,.72])*l[...,None]; c=c*(1-p[...,None])+np.array([.42,.52,.46])*p[...,None]
Image.fromarray((np.clip(c,0,1)*255).astype('uint8')).save(OUT+'bronze.png')
