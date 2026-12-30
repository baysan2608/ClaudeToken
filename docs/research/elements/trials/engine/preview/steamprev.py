import numpy as np, struct, sys
from scipy.ndimage import map_coordinates as mc
from PIL import Image
b=open(sys.argv[1],'rb').read(); F,Z,Y,X=struct.unpack('<iiii',b[:16]); V=np.frombuffer(b[16:],'u1').reshape(F,Z,Y,X,2).astype('f4')/255
bg=(np.asarray(Image.open('bg.png').convert('RGB').resize((1280,592)),'f4')/255)**2.2; out=[]
for f in (2,6,10,16):
    h=330; w=int(h*X/Y); xx=np.linspace(0,1,w); yy=np.linspace(1,0,h); T=np.ones((h,w)); C=np.zeros((h,w,3)); j=np.random.default_rng(0).random((h,w)); N=14
    for i in range(N):
        p=(i+j)/N; q=np.array([(1-p)*Z-.5,np.broadcast_to(yy[:,None],(h,w))*Y-.5,np.broadcast_to(xx,(h,w))*X-.5]); d=mc(V[f,...,0],q,order=1); L=mc(V[f,...,1],q,order=1); k=1-np.exp(-d*9/N); C+=(T*k)[...,None]*(np.array([.40,.45,.54])+np.array([1.7,1.45,1.15])*L[...,None]*.85); T*=1-k
    im=bg.copy(); y0,x0=170,620; im[y0:y0+h,x0:x0+w]=im[y0:y0+h,x0:x0+w]*T[...,None]+C*.72; out.append(Image.fromarray((np.clip(im/(1+im*.15),0,1)**(1/2.2)*255).astype('u1')).crop((440,150,1080,520)))
S=Image.new('RGB',(1280,740)); [S.paste(m,((i%2)*640,(i//2)*370)) for i,m in enumerate(out)]; S.save('s0.jpg')
