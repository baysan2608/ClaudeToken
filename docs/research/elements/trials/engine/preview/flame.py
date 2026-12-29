import numpy as np, sys, json
from scipy.ndimage import map_coordinates as mc, zoom
from PIL import Image
Q=dict(W=160,H=104,cell=.017,jac=11,vort=54.,buoy=7.5,cool=1.15,burn=1.7,swell=1.6,speed=8.5,rad=.075,co=5.5,turb=26.); Q.update(json.loads(sys.argv[1]) if len(sys.argv)>1 else {})
W,H,c=Q['W'],Q['H'],Q['cell']; dt=1/60; Y,X=np.mgrid[:H,:W].astype('f4')
s=np.zeros((4,H,W),'f4'); pr=np.zeros((H,W),'f4'); cu=pr.copy()
sm=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
R=lambda a,x,y:np.pad(a,1,mode='edge')[1+y:H+1+y,1+x:W+1+x]
def step(t):
    global s,pr,cu
    f=lambda a,x,y:mc(a,[y,x],order=1,mode='nearest')
    mx,my=X-s[0]*.5*dt/c,Y-s[1]*.5*dt/c; bx,by=X-f(s[0],mx,my)*dt/c,Y-f(s[1],mx,my)*dt/c; o=np.array([f(a,bx,by) for a in s])
    ab=np.abs(cu); gx=R(ab,1,0)-R(ab,-1,0); gy=R(ab,0,1)-R(ab,0,-1); l=np.hypot(gx,gy)+1e-3
    o[0]+=gy/l*cu*c*Q['vort']*dt; o[1]-=gx/l*cu*c*Q['vort']*dt; o[1]+=o[2]*Q['buoy']*dt; o[:2]*=1-.35*dt
    # small eddies the grid would lose, stronger where it burns, carried along with the jet
    n1=np.sin(X*c*31-t*190+np.sin(Y*c*43+t*21)*1.7); n2=np.sin(Y*c*37+t*33+np.sin(X*c*27-t*150)*1.9); o[1]+=o[2]*n1*Q['turb']*dt; o[0]+=o[2]*n2*Q['turb']*.7*dt
    b=o[2].copy(); o[2]=np.maximum(b-(Q['cool']+Q['burn']*b**3)*dt,0); o[3]=np.maximum(o[3]+((b>.12)&(b<.5))*.9*dt-.5*o[3]*dt,0)
    if .1<t<.75:
        d=np.array([1,.05+.1*np.sin(t*5)]); d/=np.hypot(*d); px,py=(X+.5)*c-.1,(Y+.5)*c-.72; al=px*d[0]+py*d[1]; ac=-px*d[1]+py*d[0]; r=Q['rad']
        o[0]+=(d[0]*Q['co']-o[0])*np.exp(-(ac/.26)**2)*np.clip(1-o[2]*2,0,1)*np.exp(-(t-.1)*4)*.35     # the blow drives air ahead of the fire: no mushroom
        k=np.clip((1-sm(r*.3,r,np.abs(ac)))*sm(-.03,.02,al)*(1-sm(.05,.16,al)),0,1); w=.70+.50*np.sin(t*47+ac*75)*np.sin(t*31+ac*40); jt=np.sin(t*23)*1.8
        for i,v in enumerate((d[0]*Q['speed']-d[1]*jt,d[1]*Q['speed']+d[0]*jt,1.25*w,0)): o[i]+= (v-o[i])*k
    dv=.5*(R(o[0],1,0)-R(o[0],-1,0)+R(o[1],0,1)-R(o[1],0,-1))*c-np.maximum(o[2]-.6,0)*Q['swell']*c*c
    cu=(R(o[1],1,0)-R(o[1],-1,0)-R(o[0],0,1)+R(o[0],0,-1))*.5/c; pr*=.8
    for _ in range(Q['jac']):
        pr=(R(pr,-1,0)+R(pr,1,0)+R(pr,0,-1)+R(pr,0,1)-dv)*.25; pr[:,0]=pr[-1]=pr[:,-1]=0
    o[0]-=.5*(R(pr,1,0)-R(pr,-1,0))/c; o[1]-=.5*(R(pr,0,1)-R(pr,0,-1))/c; o[1,0]=np.maximum(o[1,0],0); s=o
def bb(t): return np.stack([sm(.08,.50,t),sm(.24,.92,t)*.74,sm(.60,1.30,t)*.40],-1)*(.35+1.05*t)[...,None]
bg=(np.asarray(Image.open('bg.png').convert('RGB').resize((1280,592)),'f4')/255)**2.2
def draw(z=3.0):
    F=np.array([zoom(a,z,order=1) for a in s]); h,w=F.shape[1:]; yy,xx=np.mgrid[:h,:w]; b=np.array([mc(a,[yy+.014*h-F[1]*.0016*h,xx-.018*w-F[0]*.0016*w],order=1,mode='nearest') for a in F[2:]])
    t=np.maximum(F[2],b[0]*.9); cv=sm(.16,.46,t)*.94; so=np.clip(F[3]+b[1]*.5,0,1)*.38*(1-cv); C=(bb(t)*sm(.14,.42,t)[...,None]*1.15+np.array([.1,.075,.06])*so[...,None])[::-1]; A=np.clip(cv+so,0,1)[::-1][...,None]
    im=bg.copy(); y0,x0=80,560; im[y0:y0+h,x0:x0+w]=im[y0:y0+h,x0:x0+w]*(1-A)+C; return Image.fromarray((np.clip(im/(1+im*.12),0,1)**(1/2.2)*255).astype('u1'))
out=[];T=[.2,.3,.45,.6,.8,1.0]; t=0
while T:
    t+=dt; step(t)
    if t>=T[0]: out.append(draw().crop((520,60,1160,400))); T.pop(0)
S=Image.new('RGB',(1280,1020)); [S.paste(m,((i%2)*640,(i//2)*340)) for i,m in enumerate(out)]; S.save(sys.argv[2] if len(sys.argv)>2 else 'f.jpg')
