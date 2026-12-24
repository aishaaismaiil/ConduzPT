"""Relevo e alturas dos predios de um mapa maior, aproveitando o LiDAR que ja existe na zona antiga.
    python3 alarga.py novo.json antigo.json copernicus.tif saida.bin
Fora do LiDAR usa o Copernicus DEM GLO-30 (30 m, aberto). Esse modelo "ve" os predios: desconta-se a altura
dos predios do mapa (desfocada, coeficiente acertado com o LiDAR na zona comum). Erro tipico: 4 m."""
import sys, json, math, os
import numpy as np, tifffile
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from scipy.spatial import cKDTree
novo, antigo, dem, sai = sys.argv[1:5]
D = json.load(open(novo)); A = json.load(open(antigo)); la0, lo0 = D['origin']['lat'], D['origin']['lon']; KX = 111320 * math.cos(math.radians(la0)); KZ = 110574.0
T = tifffile.imread(dem); N = T.shape[0]
def le(x, zz): return nd.map_coordinates(T, [(math.floor(la0) + 1 - (la0 - zz / KZ)) * N, (lo0 + x / KX - math.floor(lo0)) * N], order=1, mode='nearest')
b = D['bounds']; s = 5.0; x0, z0 = math.floor(b['min_x'] / s) * s - 60, math.floor(b['min_z'] / s) * s - 60; nx, nz = int((b['max_x'] + 60 - x0) / s) + 1, int((b['max_z'] + 60 - z0) / s) + 1
gx, gz = np.meshgrid(x0 + np.arange(nx) * s, z0 + np.arange(nz) * s); G = np.maximum(0, le(gx, gz))
t = A['terrain']; L = np.fromfile(os.path.join(os.path.dirname(os.path.abspath(antigo)), t['file'].replace('res://', '')), '<f4').reshape(t['nz'], t['nx'])
u, v = (gx - t['x0']) / t['step'], (gz - t['z0']) / t['step']; den = (u >= 0) & (v >= 0) & (u <= t['nx'] - 1) & (v <= t['nz'] - 1); LL = nd.map_coordinates(L, [v, u], order=1, mode='nearest')
print('DEM em bruto - LiDAR: media %.1f, desvio %.1f' % ((G - LL)[den].mean(), (G - LL)[den].std()))
im = Image.new('F', (nx, nz)); dr = ImageDraw.Draw(im); por = [((sum(p[0] for p in q['points']) / len(q['points']), sum(p[1] for p in q['points']) / len(q['points'])), q) for q in A['buildings']]
for q in D['buildings']: dr.polygon([((p[0] - x0) / s, (p[1] - z0) / s) for p in q['points']], fill=float(q['height']))
C = nd.gaussian_filter(np.asarray(im), 5); m = den & (LL > 1); X = np.c_[C[m], np.ones(m.sum())]; k = np.linalg.lstsq(X, (G - LL)[m], rcond=None)[0]
g = nd.gaussian_filter(G - k[0] * C - np.minimum(k[1], G), 6); print('corrigido: desvio %.1f media %.1f, coeficientes' % ((g - LL)[m].std(), (g - LL)[m].mean()), k)
# o erro no limite do LiDAR espalha-se para fora e desaparece aos poucos: sem degraus
E = np.where(den, LL - g, 0.0); d, (iz, ix) = nd.distance_transform_edt(~den, return_indices=True); med = float(E[den].mean()); fora = nd.gaussian_filter(E[iz, ix], 5) ; k = np.exp(-d * s / 260); W = np.where(den, LL, g + np.where(den, 0, fora * k + med * (1 - k)))
bl = np.clip(d / 4, 0, 1); W = np.where((d > 0) & (d < 10), nd.gaussian_filter(W, 2) * bl + (1 - bl) * W, W); W = np.maximum(W, 0).astype('<f4'); W.tofile(sai)
D['terrain'] = dict(file='res://' + os.path.basename(sai), x0=x0, z0=z0, step=s, nx=nx, nz=nz, min=float(W.min()), max=float(W.max()), source='LiDAR DGT 2024 (MDT-2m) + Copernicus GLO-30')
# predios: altura LiDAR quando o mesmo predio existe no mapa antigo
c = lambda P: (sum(p[0] for p in P) / len(P), sum(p[1] for p in P) / len(P)); T = cKDTree([c(q['points']) for q in A['buildings']]); n = 0
for q in D['buildings']:
    dd, i = T.query(c(q['points']))
    if dd < 1.5: o = A['buildings'][i]; q['height'] = o['height']; q['h_src'] = o.get('h_src', ''); n += 1
T = cKDTree([p[:2] for p in A['trees']]); m = 0
for i, q in enumerate(D['trees']):
    dd, j = T.query(q[:2])
    if dd < 1 and len(A['trees'][j]) > 2: D['trees'][i] = A['trees'][j]; m += 1
for k in ('metro', 'bus_stops'): D.pop(k, None)
json.dump(D, open(novo, 'w'), ensure_ascii=False, separators=(',', ':')); print('predios com LiDAR', n, 'de', len(D['buildings']), 'arvores', m, 'relevo', nx, nz, W.max())
