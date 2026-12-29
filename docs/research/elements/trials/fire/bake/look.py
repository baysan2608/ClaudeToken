import gzip, struct, numpy as np, sys, glob
from PIL import Image
def uni(p):
    b=gzip.open(p,'rb').read(); id_=b[:4]
    dx,dy,dz,gt,et,bpe=struct.unpack('6i',b[4:28])
    hs={b'MNT3':4+4*6+256+8,b'MNT2':4+4*6+256+8}.get(id_,None)
    n=dx*dy*dz*bpe; h=len(b)-n
    a=np.frombuffer(b[h:],np.float32)
    return a.reshape(dz,dy,dx,-1).squeeze(), h, id_
if __name__=='__main__':
    d=sys.argv[1]; fr=[int(x) for x in sys.argv[2].split(',')]; rows=[]
    for i in fr:
        a={}
        for k in ('density','flame','heat','fuel','react'):
            try: a[k],h,_=uni(f'{d}/data/{k}_{i:04d}.uni')
            except Exception as e: a[k]=None
        if i==fr[0]: print({k:(v.shape if v is not None else None) for k,v in a.items()},h)
        print(i,{k:round(float(v.max()),2) for k,v in a.items() if v is not None})
        f=a['flame'].sum(1)[::-1]; s=a['density'].sum(1)[::-1]
        im=np.stack([f/8,s/8,a['heat'].sum(1)[::-1]/8],-1); rows.append((np.clip(im,0,1)*255).astype(np.uint8))
    w=2; rows+= [rows[-1]*0]*((-len(rows))%w)
    Image.fromarray(np.vstack([np.hstack(rows[j:j+w]) for j in range(0,len(rows),w)])).resize((rows[0].shape[1]*w*4,rows[0].shape[0]*(len(rows)//w)*4)).save(sys.argv[3])
