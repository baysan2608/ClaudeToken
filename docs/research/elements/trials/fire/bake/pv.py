import numpy as np, sys
from PIL import Image
def ramp(t):
    p=[(0,(0.03,.024,.02)),(.10,(.05,.03,.02)),(.25,(.30,.02,.001)),(.45,(.80,.08,.002)),(.65,(1.12,.22,.006)),(.85,(1.3,.58,.05)),(1.0,(1.7,1.15,.3))]
    x=[a for a,_ in p]; return np.stack([np.interp(t,x,[c[i] for _,c in p]) for i in range(3)],-1)
a=np.asarray(Image.open(sys.argv[1])).astype(np.float32)/255
h,al=a[...,0],a[...,1:2]; bg=np.array([.30,.25,.19]); c=ramp(h)*al+bg*(1-al); c=c/(1+c*.3)*1.2
im=Image.fromarray((np.clip(c,0,1)**(1/2.2)*255).astype(np.uint8)); im.resize((1536,int(im.height*1536/im.width))).save(sys.argv[2],quality=90)
