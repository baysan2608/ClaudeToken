"""The flame card of fire_book.gdshader, worked out in numpy through the game's own camera (values printed by a headless run of vfx_stage)
and laid over a picture of the game without that flame. No engine render: tone mapping is matched by eye to the flame in the old picture."""
import numpy as np, sys
from PIL import Image, ImageFilter, ImageDraw
W,H=1280,592
def cam(bx,by,bz,p,fov): return np.array([bx,by,bz]).T,np.array(p),fov
C=cam((0.968691,0,-0.248271),(-0.04061,0.986532,-0.158449),(0.244927,0.16357,0.955644),(1.425868,2.490542,11.50411),54.1000785)
hand=np.array((0.149162,0.764408,6.729261)); ax=np.array((-0.154858,0.052326,-0.98655)); ax/=np.linalg.norm(ax)
book=np.asarray(Image.open('bake/book.png')).astype(np.float32)/255
def cell(c,i,view):
    n=view*16+i; x0=(n%4)*256; y0=(n//4)*85
    x=np.clip(c[...,0],.004,.996)*256-.5+x0; y=np.clip(c[...,1],.012,.988)*85-.5+y0
    xi=np.floor(x).astype(int); yi=np.floor(y).astype(int); fx=(x-xi)[...,None]; fy=(y-yi)[...,None]; xi=np.clip(xi,0,1022); yi=np.clip(yi,0,1018)
    return (book[yi,xi]*(1-fx)+book[yi,xi+1]*fx)*(1-fy)+(book[yi+1,xi]*(1-fx)+book[yi+1,xi+1]*fx)*fy
def tone(h):
    p=[(0,(30,24,22)),(.10,(45,18,12)),(.22,(120,22,10)),(.40,(196,48,16)),(.60,(236,100,30)),(.80,(250,166,58)),(1.0,(255,232,150))]
    x=[a for a,_ in p]; return np.stack([np.interp(h,x,[c[i] for _,c in p]) for i in range(3)],-1)
def draw(bg,frame,L,thick,lift,mask):
    B,P,fov=C; size=L/3.7; f=1/np.tan(np.radians(fov)/2)
    toV=lambda q:(q-P)@B
    o=toV(hand); a=ax@B; up=np.array([0,1,0])@B; mid=o+a*2*size; mid/=np.linalg.norm(mid); c=a@mid; sn=np.sqrt(1-c*c); view=0 if sn>.86 else 1 if sn>.55 else 2
    t=np.cross(a,mid); t/=np.linalg.norm(t); t=-t if t@up<0 else t
    k=np.clip((sn-.35)/(.12-.35),0,1); k=k*k*(3-2*k); fa=a-mid*c*k*.9; fa/=np.linalg.norm(fa)
    print('sin',round(float(sn),2),'view',view)
    # ray / plane (lift left out of the inverse, added as a vertical shift)
    xs=(np.arange(W)+.5)/W*2-1; ys=1-(np.arange(H)+.5)/H*2; X,Y=np.meshgrid(xs*W/H/f,ys/f); D=np.stack([X,Y,-np.ones_like(X)],-1)
    n=np.cross(fa,t); r=(o@n)/(D@n+1e-9); Q=D*r[...,None]-o; s=Q@fa/size; w=Q@t/thick
    u=(s+.35)/5.10; w=w-lift*u*u/thick*float(up@t); v=1-(w+.80)/1.70; inside=(r>0)&(u>0)&(u<1)&(v>0)&(v<1)
    cc=np.stack([u,v],-1); i=int(frame); ff=frame-i; j=min(i+1,15)
    m0=(cell(cc,i,view)[...,2:]*2-1)*.25; m1=(cell(cc,j,view)[...,2:]*2-1)*.25
    g=cell(cc-m0*ff,i,view)*(1-ff)+cell(cc+m1*(1-ff),j,view)*ff
    al=np.clip(g[...,1]*1.15,0,1)*inside*(1-mask); he=np.clip(g[...,0]*1.05,0,1)
    k=np.clip((he-.10)/.35,0,1); al=al*(.70+.26*k)
    return bg*(1-al[...,None])+tone(he)*al[...,None], float((inside*(1-mask)).mean())
if __name__=='__main__':
    src=Image.open('now_kiln/flare_r_0.12.jpg').convert('RGB'); bg=np.asarray(src).astype(np.float32)
    m=Image.new('L',(W,H),0); ImageDraw.Draw(m).polygon([tuple(map(float,q.split(','))) for q in open('bake/player.txt').read().split()],fill=255); m=np.asarray(m.filter(ImageFilter.GaussianBlur(.8))).astype(np.float32)/255
    for t in (0.10,0.22,0.36,0.50):
        fr=min(t/.60,1)**.72*14
        im,cov=draw(bg,fr,5.0,.92,.5*t*t,m); print(t,round(fr,1),'card covers',round(cov*100,1),'%')
        Image.fromarray(np.clip(im,0,255).astype(np.uint8)).save(f'projected_flare_p_{t:.2f}.jpg',quality=92)
