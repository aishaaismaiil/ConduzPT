"""Cidade ao longe (sem fim do mundo): relevo e predios reais a volta da zona conduzivel.
    python3 longe.py mapa.json x0 z0 x1 z1 copernicus.tif g613.shp[,g611.shp] saida.json
Relevo Copernicus GLO-30 numa grelha de 80 m (22 x 18 km); predios 3D-GloBFP (> 160 m2) reduzidos a caixas:
x, z (metros), largura, comprimento, altura, angulo."""
import sys, json, math, zlib, base64
import numpy as np, tifffile, shapefile
from scipy import ndimage as nd
from shapely.geometry import Polygon
src, x0, z0, x1, z1, dem, shps, out = sys.argv[1], *map(float, sys.argv[2:6]), *sys.argv[6:9]
D = json.load(open(src)); la0, lo0 = D['origin']['lat'], D['origin']['lon']; KX = 111320 * math.cos(math.radians(la0)); KZ = 110574.0; s = 80; X0, Z0, nx, nz = -11000, -8000, 276, 226
T = nd.gaussian_filter(nd.percentile_filter(tifffile.imread(dem)[600:2100, 2300:3600], 25, 3), 1); gx, gz = np.meshgrid(X0 + np.arange(nx) * s, Z0 + np.arange(nz) * s); N = 3600
la = la0 - gz / KZ; lo = lo0 + gx / KX; H = nd.map_coordinates(T, [(39 - la) * N - 600, (lo + 10) * N - 2300], order=1, mode='nearest'); H[H < 1.2] = -3
t = D['terrain']; L = np.fromfile(t['file'].replace('res://', ''), '<f4').reshape(t['nz'], t['nx']); u, v = (gx - t['x0']) / t['step'], (gz - t['z0']) / t['step']; m = (u > 0) & (v > 0) & (u < t['nx'] - 1) & (v < t['nz'] - 1); H[m] = nd.map_coordinates(nd.minimum_filter(L, 9), [v[m], u[m]], order=1); H[m & (H < .6)] = -3
B = []
for f in shps.split(','):
    R = shapefile.Reader(f); hi = [q[0] for q in R.fields[1:]].index('Height')
    b = [lo0 - 8600 / KX, la0 - 7500 / KZ, lo0 + 7000 / KX, la0 + 6000 / KZ]
    for q in R.iterShapeRecords(bbox=b):
        P = [((a - lo0) * KX, -(c - la0) * KZ) for a, c in q.shape.points[:(list(q.shape.parts) + [None])[1]]]
        if len(P) < 4: continue
        g = Polygon(P); cx, cz = g.centroid.x, g.centroid.y; dd = math.hypot(max(x0 - cx, 0, cx - x1), max(z0 - cz, 0, cz - z1))
        if dd < 12 or g.area < 160 + dd * .12: continue
        e = list(g.minimum_rotated_rectangle.exterior.coords); a, c = math.dist(e[0], e[1]), math.dist(e[1], e[2]); k = math.sqrt(min(1, g.area / max(a * c, 1))); B.append((cx, cz, a * k, c * k, min(120, max(4, q.record[hi])), math.atan2(-(e[1][1] - e[0][1]), e[1][0] - e[0][0]) % math.pi, dd))
B.sort(key=lambda q: q[6]); B = B[:14000]; A = np.array([[q[0], q[1], q[2] * 10, q[3] * 10, q[4] * 10, q[5] * 1000] for q in B]).round().astype('<i2'); b64 = lambda a: base64.b64encode(zlib.compress(a.tobytes(), 9)[2:-4]).decode()
J = dict(x0=X0, z0=Z0, s=s, nx=nx, nz=nz, h=b64(np.round(H * 10).astype('<i2')), ed=b64(A.T.copy())); json.dump(J, open(out, 'w'), separators=(',', ':')); print('predios ao longe', len(B), 'ate', round(B[-1][6]) if B else 0, 'm;', len(json.dumps(J)) // 1024, 'KB', H.max())
