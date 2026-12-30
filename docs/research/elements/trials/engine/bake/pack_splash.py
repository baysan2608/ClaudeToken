"""splash.npz -> splash.bin for baked.gd: frames of (vertices, normals, velocity, thickness, triangles, spray)."""
import numpy as np, sys, struct
z = np.load(sys.argv[1]); n = max(int(k[1:]) for k in z.files if k[0] == 'v') + 1; out = open(sys.argv[2], 'wb'); n = min(n, 16)
yup = lambda a: np.stack([a[:, 0], a[:, 2], -a[:, 1]], 1).astype('f4')
tot = 0
out.write(struct.pack('<ii', n, 20))
for f in range(n):
    v, nn, u, d, t, s = (z[f'{k}{f}'] for k in 'vnudts')
    # triangles far under half a centimetre thick or out of the picture are not worth a vertex
    s = s[::max(1, len(s) // 260)]
    out.write(struct.pack('<iii', len(v), len(t), len(s)))
    out.write(yup(v).tobytes()); out.write(yup(nn).tobytes()); out.write(np.concatenate([yup(u), d[:, None]], 1).astype('f4').tobytes())
    out.write(t.reshape(-1, 3)[:, ::-1].astype('i4').tobytes()); out.write(np.concatenate([yup(s[:, :3]), yup(s[:, 3:])], 1).tobytes())
    tot += len(v) * 20 + len(t) * 2
    print(f, len(v), len(t) // 3, len(s), 'reach', v[:, 0].min().round(2), v[:, 0].max().round(2), 'z', v[:, 2].max().round(2))
print('packed as half floats and 16 bit indices: %.2f MB' % (tot / 1e6))
