"""Luz calculada antes (poupa segundos e memoria no computador de quem joga):
    python3 luz.py mapa.bin saida.webp
R = sombra de contacto junto aos predios, G = sombra do sol, B = berma empoeirada; 1 pixel = 1 m."""
import sys, json, zlib, base64, math
import numpy as np
from scipy import ndimage as nd
from PIL import Image, ImageDraw
M = json.loads(zlib.decompress(open(sys.argv[1], 'rb').read())); inf = lambda s: zlib.decompress(base64.b64decode(s), -15)
r = M['ras']; R = np.frombuffer(inf(r['d']), 'u1').reshape(r['nz'], r['nx'])[::2, ::2]; t = M['ter']; T = np.cumsum(np.frombuffer(inf(t['d']), '<i2').reshape(t['nz'], t['nx']).astype('i4'), 1) / 100
H, W = R.shape; x0, z0 = M['lim'][:2]; j, i = np.mgrid[0:H, 0:W]; solo = nd.map_coordinates(T, [(j + z0 - t['z0']) / t['s'], (i + x0 - t['x0']) / t['s']], order=1, mode='nearest').astype('f4')
im = Image.new('F', (W, H)); d = ImageDraw.Draw(im)
for e in sorted(M['ed'], key=lambda e: e['h']):
    for k, p in enumerate(e['p']): d.polygon([(p[q] / 100 - x0, p[q + 1] / 100 - z0) for q in range(0, len(p), 2)], fill=0 if k else e['h'] + (1.5 if e['i'] else .6))
alt = solo + np.asarray(im); a = (R == 15).astype('f4'); u = nd.uniform_filter; A1 = u(u(a, 3), 3); A2 = u(u(a, 9), 7); B = u((R > 2).astype('f4'), 3)
SOL = np.array([math.cos(.95) * math.cos(.44), math.sin(.44), math.sin(.95) * math.cos(.44)]); L = math.hypot(SOL[0], SOL[2]); dx, dz, tg = SOL[0] / L, SOL[2] / L, SOL[1] / L; lz = np.ones((H, W), 'f4')
for s in list(range(1, 12)) + list(range(12, 90, 2)):
    q = nd.shift(alt, (-dz * s, -dx * s), order=0, mode='constant', cval=-99); lz[q > solo + .3 + s * tg] = 0
lz[R == 15] = 1; A = np.maximum(A1 * .9, A2 * 1.15); o = np.stack([1 - np.clip(A, 0, .8), lz, np.clip(B * 2.2, 0, 1)], -1)
Image.fromarray(np.uint8(o * 255)).save(sys.argv[2], quality=78, method=6); import os; print(W, H, os.path.getsize(sys.argv[2]) // 1024, 'KB')
