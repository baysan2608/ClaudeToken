import sys; sys.argv=['x',sys.argv[1]] ; sys.path.insert(0,'tools/blender_env')
from check_fit import load,GLB
from collections import Counter
c=Counter()
for n,(v,f) in load(GLB).items():
    z,m=n.split('__')[:2]; 
    zz='outside' if z.startswith('outside') else 'rotor' if z=='rotor' else z if z in('court','shadow','lights') else 'walls'
    c[(zz,m)]+=len(f)
for k,v in sorted(c.items()): print(k,v)
print('leaves',sum(v for k,v in c.items() if k[1]=='foliage'),'outside other',sum(v for k,v in c.items() if k[0]in('outside','rotor') and k[1]!='foliage'),'total',sum(c.values()))
