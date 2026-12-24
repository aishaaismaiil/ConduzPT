"""Constroi o mapa do jogo a partir dos dados reais (OSM em bruto + JSON do projeto com alturas LiDAR).
    python3 mapa.py zona.json 'pasta/osm_*.osm' x0 z0 x1 z1 saida.bin
O chao e uma unica particao do plano (asfalto, passeio, lancil, relva, estacionamento, caminhos, escadas...):
nada se sobrepoe e nao ha buracos. Tudo em centimetros. A saida e JSON comprimido (deflate)."""
import sys, json, glob, math, zlib, base64, os, collections, random
import xml.etree.ElementTree as ET
import numpy as np, shapely, triangle
from shapely.geometry import Polygon, LineString, Point, box, MultiPolygon
from shapely.ops import unary_union, linemerge
from shapely.strtree import STRtree
from shapely.prepared import prep
src, pat, x0, z0, x1, z1, out = sys.argv[1], sys.argv[2], *map(float, sys.argv[3:7]), sys.argv[7]
D = json.load(open(src)); BAIXA = os.path.basename(src).startswith(('lisboa', 'centro')); random.seed(5); rng = np.random.default_rng(5)
o = D['origin']; lat0, lon0 = (o['lat'], o['lon']) if isinstance(o, dict) else o
KX, KZ = 111320 * math.cos(math.radians(lat0)), 110574.0
CLIP = box(x0, z0, x1, z1); BIG = box(x0 - 60, z0 - 60, x1 + 60, z1 + 60)
# ------------------------------------------------------------------ OSM
N, W, R = {}, {}, {}
for f in sorted(glob.glob(pat)):
    for e in ET.parse(f).getroot():
        i = e.get('id'); t = {k.get('k'): k.get('v') for k in e.findall('tag')}
        if e.tag == 'node': N[i] = ((float(e.get('lon')) - lon0) * KX, -(float(e.get('lat')) - lat0) * KZ, t)
        elif e.tag == 'way': W[i] = ([n.get('ref') for n in e.findall('nd')], t)
        elif e.tag == 'relation': R[i] = ([(m.get('type'), m.get('ref'), m.get('role')) for m in e.findall('member')], t)
# alinhar com o JSON (outra constante de projecao): comparar semaforos/passadeiras
def pts(w): return [N[n][:2] for n in w if n in N]
jr = D['roads'][0]['points']; best = None
nm = [w for w, t in W.values() if t.get('name') == D['roads'][0]['name']]
sig = np.array([v[:2] for v in N.values() if v[2].get('highway') == 'traffic_signals']); js = np.array(D['signals'])
if len(sig) and len(js):
    dd = np.linalg.norm(js[:, None] - sig[None], axis=2); j = dd.argmin(1); d = dd.min(1); ok = d < 8
    AX = np.polyfit(sig[j[ok], 0], js[ok, 0], 1); AZ = np.polyfit(sig[j[ok], 1], js[ok, 1], 1); print('ajuste', AX, AZ, 'erro m', round(float(np.abs(np.polyval(AX, sig[j[ok], 0]) - js[ok, 0]).max()), 2))
    N = {k: (AX[0] * v[0] + AX[1], AZ[0] * v[1] + AZ[1], v[2]) for k, v in N.items()}
def area_of(i):
    p = pts(W[i][0]); return Polygon(p).buffer(0) if len(p) >= 4 and W[i][0][0] == W[i][0][-1] else None
def areas(pred):
    L = []
    for i, (w, t) in W.items():
        if pred(t):
            a = area_of(i)
            if a is not None and not a.is_empty: L.append((a, t))
    for m, t in R.values():
        if t.get('type') == 'multipolygon' and pred(t):
            for role, sg in (('outer', 1), ('inner', -1)):
                ls = [LineString(pts(W[r][0])) for ty, r, ro in m if ty == 'way' and r in W and (ro or 'outer') == role and len(pts(W[r][0])) > 1]
                if not ls: continue
                g = shapely.polygonize([unary_union(ls)]); g = unary_union([x for x in g.geoms])
                if sg > 0: A = g
                else: A = A.difference(g)
            if ls or A is not None:
                try:
                    if not A.is_empty: L.append((A.buffer(0), t))
                except NameError: pass
    return [(a, t) for a, t in L if a.intersects(BIG)]
# ------------------------------------------------------------------ ruas
DR = {'motorway': 3.5, 'trunk': 3.5, 'primary': 3.2, 'secondary': 3.1, 'tertiary': 3.1, 'unclassified': 3.0, 'residential': 2.9, 'living_street': 2.8, 'service': 2.7}
VEL = {'motorway': 100, 'trunk': 80, 'primary': 50, 'secondary': 50, 'tertiary': 50, 'unclassified': 50, 'residential': 50, 'living_street': 20, 'service': 30}
def num(s, d=None):
    try: return float(str(s).split(';')[0].replace(',', '.').split()[0])
    except Exception: return d
roads = []; RUA = ('Rua', 'Travessa', 'Beco', 'Largo', 'Calçada', 'Praça', 'Avenida', 'Pátio', 'Estrada', 'Azinhaga')
for i, (w, t) in W.items():
    h = t.get('highway', ''); b = h.replace('_link', ''); pdn = False
    if t.get('area') != 'yes' and 'bridge' not in t and t.get('tunnel') != 'yes' and t.get('indoor') != 'yes' and (h == 'pedestrian' or (h == 'footway' and t.get('name', '').startswith(RUA) and not t.get('footway'))): pdn = True; b = 'living_street'
    if b not in DR or t.get('area') == 'yes' or len(pts(w)) < 2: continue
    if not LineString(pts(w)).intersects(BIG): continue
    tun = t.get('tunnel') in ('yes', 'covered') ; ow = t.get('oneway') in ('yes', '-1', 'true', '1') or t.get('junction') in ('roundabout', 'circular') or (b == 'motorway')
    if t.get('oneway') == '-1': w = w[::-1]
    nl = int(num(t.get('lanes'), 0) or 0); lf = int(num(t.get('lanes:forward'), 0) or 0); lb = int(num(t.get('lanes:backward'), 0) or 0)
    if not nl: nl = lf + lb or ((2 if b in ('trunk', 'motorway') and '_link' not in h else 1) if ow else 2)
    if ow: lf, lb = nl, 0
    elif not (lf and lb): lb = lb or max(1, nl // 2); lf = lf or max(1, nl - lb)
    lw = DR[b]; wd = num(t.get('width')) or (nl * lw + (0.9 if ow and nl == 1 else 0.3))
    if b == 'service': wd = num(t.get('width')) or (3.4 if ow or t.get('service') in ('driveway', 'alley') else 5.2)
    if b == 'residential' and not ow and not t.get('lanes'): wd = num(t.get('width')) or 6.0
    if t.get('junction') in ('roundabout', 'circular') and nl == 1: wd = 5.2
    pk = {}
    for s in ('left', 'right'):
        v = t.get(f'parking:lane:{s}') or t.get('parking:lane:both') or t.get(f'parking:{s}:orientation') or t.get('parking:both:orientation')
        if v in ('parallel', 'diagonal', 'perpendicular'): pk[s] = v
    if t.get('surface') in ('sett', 'cobblestone', 'unhewn_cobblestone', 'paving_stones') or (BAIXA and b in ('living_street',)): sf = 1
    else: sf = 0
    if pdn: wd = min(max(num(t.get('width')) or 3.6, 3.2), 5.0); sf = 1; lf = 1; lb = 0; nl = 1; ow = False
    lay = int(num(t.get('layer'), 0) or 0); br = 'bridge' in t and t['bridge'] != 'no'
    roads.append(dict(id=i, n=[n for n in w if n in N], c=b, link='_link' in h, nome=t.get('name', ''), ow=ow, lf=lf, lb=lb, lw=lw, w=wd, v=int(num(t.get('maxspeed'), VEL[b]) or VEL[b]), sf=sf, rb=t.get('junction') in ('roundabout', 'circular'), br=br, tun=tun or lay < 0, lay=lay, sw=t.get('sidewalk') or ('no' if t.get('sidewalk:both') == 'no' else ''), pk=pk, tl=t.get('turn:lanes') or t.get('turn:lanes:forward') or '', dest=t.get('destination', ''), svc=t.get('service', ''), acc=t.get('access', ''), pd=pdn, be=False))
use = collections.Counter(n for r in roads for n in r['n']); print('ruas', len(roads), 'pontes', sum(r['br'] for r in roads), 'tuneis', sum(r['tun'] for r in roads))
gnd = [r for r in roads if not r['br'] and not r['tun']]
for r in roads: r['ln'] = LineString([N[n][:2] for n in r['n']])
def P(L): return unary_union([g for g in L if g is not None and not g.is_empty]) if L else Polygon()
bld = []
for b in D['buildings']:
    p = Polygon(b['points']).buffer(0)
    if p.geom_type == 'MultiPolygon': p = max(p.geoms, key=lambda q: q.area)
    if p.area < 8 or not p.representative_point().within(CLIP): continue
    bld.append((p.simplify(0.12), b))
# partes repetidas dentro de um edificio maior: fica so a mais alta que sobressai
tr = STRtree([p for p, _ in bld]); drop = set()
for i, (p, b) in enumerate(bld):
    for j in tr.query(p):
        if j != i and j not in drop and bld[j][0].area > p.area * 1.02 and p.intersection(bld[j][0]).area > 0.85 * p.area and b['height'] <= bld[j][1]['height'] + 1.5: drop.add(i); break
bld = [x for i, x in enumerate(bld) if i not in drop]; print('edificios', len(bld), 'repetidos', len(drop))
roofonly = areas(lambda t: t.get('building') == 'roof')
BU = P([p for p, _ in bld])
passa = P([r['ln'].buffer(r['w'] / 2) for r in gnd if W[r['id']][1].get('tunnel') == 'building_passage'])
def faixa(L, extra=0.0, cap=1): return P([r['ln'].buffer(r['w'] / 2 + extra, cap_style=cap, join_style=1, quad_segs=5) for r in L])
# ------------------------------------------------------------------ ruas entre predios: medir o espaco livre, centrar a via e ajustar a largura
def folga():
    rs = .25; gx_, gz_ = int((x1 - x0) / rs), int((z1 - z0) / rs); from PIL import Image, ImageDraw
    im = Image.new('L', (gx_, gz_)); dr = ImageDraw.Draw(im)
    for p, _ in bld:
        dr.polygon([((a - x0) / rs, (b - z0) / rs) for a, b in p.exterior.coords], fill=1)
        for q in p.interiors: dr.polygon([((a - x0) / rs, (b - z0) / rs) for a, b in q.coords], fill=0)
    G = np.asarray(im).copy(); est = collections.Counter(); novos = {}
    def livre(X, Z, NX, NZ):
        d = np.full(len(X), 7.0)
        for k in np.arange(7, -.01, -.25):
            i = ((X + NX * k - x0) / rs).astype(int); j = ((Z + NZ * k - z0) / rs).astype(int); ok = (i >= 0) & (j >= 0) & (i < gx_) & (j < gz_); h = np.zeros(len(X), bool); h[ok] = G[j[ok], i[ok]] > 0; d[h] = k
        return d
    for r in gnd:
        L = r['ln']
        if L.length < 2 or W[r['id']][1].get('tunnel') == 'building_passage': continue
        c = [N[n][:2] for n in r['n']]; S = []; q = 0  # amostras: (id do no ou None, ponto)
        for i, n in enumerate(r['n']):
            S.append((n, c[i]))
            if i + 1 < len(c):
                d = math.dist(c[i], c[i + 1]); k = int(d / 3)
                for j in range(1, k + 1): u = j / (k + 1); S.append((None, (c[i][0] + (c[i + 1][0] - c[i][0]) * u, c[i][1] + (c[i + 1][1] - c[i][1]) * u)))
        P_ = np.array([p for _, p in S]); D_ = np.gradient(P_, axis=0); D_ /= np.hypot(*D_.T)[:, None] + 1e-9; NX, NZ = -D_[:, 1], D_[:, 0]
        a, b = livre(P_[:, 0], P_[:, 1], NX, NZ), livre(P_[:, 0], P_[:, 1], -NX, -NZ); g = a + b; m = np.minimum(a, b); mei = slice(1, -1) if len(S) > 3 else slice(None)
        nec = min(r['w'] / 2 + .35, 3.2)
        if m[mei].min() >= nec: continue
        gm = float(np.percentile(g[mei], 12)); est['apertadas'] += 1
        if gm < 2.7: r['be'] = True; est['becos (carro nao cabe)'] += 1; continue
        off = np.where(m < nec, np.minimum(nec - m, np.maximum(0, g / 2 - m)), 0) * np.where(a > b, 1, -1); off = np.convolve(np.pad(off, 2, 'edge'), [.1, .2, .4, .2, .1], 'valid'); w0 = r['w']; r['w'] = max(2.7, min(w0, gm - .5)); est['estreitadas'] += r['w'] < w0 - .1
        if r['w'] < 4.6 and not r['ow']: r['mao'] = 1
        nn = []
        for i, (n, p) in enumerate(S):
            q = (p[0] + NX[i] * off[i], p[1] + NZ[i] * off[i])
            if n is None:
                if abs(off[i]) < .12: continue
                n = 's%s_%d' % (r['id'], i); N[n] = (*q, {})
            elif abs(off[i]) > .05: novos.setdefault(n, []).append((NX[i] * off[i], NZ[i] * off[i]))
            nn.append(n)
        r['n'] = nn
    for n, l in novos.items(): v = N[n]; k = len(l); N[n] = (v[0] + sum(q[0] for q in l) / k, v[1] + sum(q[1] for q in l) / k, v[2])
    for r in roads: r['ln'] = LineString([N[n][:2] for n in r['n']])
    print('folga entre predios', dict(est))
folga(); becos_ = [r for r in gnd if r['be']]; gnd = [r for r in gnd if not r['be']]
asf = faixa([r for r in gnd if r['c'] != 'service']); serv = faixa([r for r in gnd if r['c'] == 'service'])
estac = []
for r in gnd:
    for s, v in r['pk'].items():
        d = r['w'] / 2; larg = {'parallel': 2.1, 'diagonal': 4.4, 'perpendicular': 4.8}[v]; L = r['ln']
        if L.length < 18: continue
        q = shapely.ops.substring(L, 7, L.length - 7).buffer((d + larg) * (1 if s == 'left' else -1) * -1, single_sided=True, cap_style=2); estac.append((q.buffer(0), r, s, v))
R4 = 3.5 if not BAIXA else 2.2
pav = asf.union(serv); pav = pav.buffer(R4, quad_segs=5).buffer(-R4 - 1.1, quad_segs=5).buffer(1.1, quad_segs=5).union(faixa(gnd, -0.05))
pav = pav.buffer(1.0, join_style=2).buffer(-1.0, join_style=2)
parkA = P([a for a, t in areas(lambda t: t.get('amenity') == 'parking' and t.get('parking', 'surface') in ('surface', 'street_side', 'lane'))])
parkL = P([e[0] for e in estac]); BUf = BU.buffer(0.12, join_style=2)
pav = pav.difference(BUf).union(passa); parque = parkA.union(parkL).difference(pav).difference(BUf).buffer(-0.2).buffer(0.2)
sett = P([r['ln'].buffer(r['w'] / 2 + 3, cap_style=2) for r in gnd if r['sf']]).difference(P([r['ln'].buffer(r['w'] / 2 + .3, cap_style=2) for r in gnd if not r['sf'] and r['c'] != 'service'])).intersection(pav)
def comp(r):
    if r['c'] in ('trunk', 'motorway') or r['link'] or r['sw'] == 'no' : return 0
    if r['c'] == 'service': return 0 if not BAIXA else 1.2
    return {'primary': 3.0, 'secondary': 2.8}.get(r['c'], 2.2)
pas = P([r['ln'].buffer(r['w'] / 2 + comp(r) + (max([{'parallel': 2.1, 'diagonal': 4.4, 'perpendicular': 4.8}[v] for v in r['pk'].values()] or [0])), quad_segs=5) for r in gnd if comp(r) > 0])
pas = pas.buffer(2.0).buffer(-2.0)
if BAIXA: pas = pas.union(BU.buffer(3.2).difference(BU)).union(pav.buffer(7).buffer(-1))
FT = ('footway', 'path', 'pedestrian', 'cycleway', 'track', 'steps')
def larg(t): return num(t.get('width')) or {'footway': 2.0, 'path': 1.5, 'pedestrian': 5.0, 'cycleway': 2.4, 'track': 3.0, 'steps': 2.6}[t['highway']]
fw = [(LineString(pts(w)), t) for w, t in W.values() if t.get('highway') in FT and len(pts(w)) > 1 and t.get('area') != 'yes' and t.get('tunnel') != 'yes' and 'bridge' not in t and int(num(t.get('layer'), 0) or 0) >= 0 and t.get('indoor') != 'yes']
cam = P([r['ln'].buffer(1.4) for r in becos_] + [l.buffer(larg(t) / 2, quad_segs=3) for l, t in fw if t['highway'] not in ('steps', 'cycleway', 'track') and t.get('footway') != 'crossing' and l.intersects(BIG)])
ciclo = P([l.buffer(larg(t) / 2, quad_segs=3) for l, t in fw if t['highway'] == 'cycleway' and l.intersects(BIG)])
terra = P([l.buffer(larg(t) / 2, quad_segs=3) for l, t in fw if t['highway'] == 'track' or t.get('surface') in ('dirt', 'ground', 'unpaved', 'gravel', 'compacted', 'earth') and l.intersects(BIG)])
esc = [(l, larg(t)) for l, t in fw if t['highway'] == 'steps' and l.intersects(CLIP) and l.length > 1]
escP = P([l.buffer(w / 2, cap_style=2) for l, w in esc])
ped = P([a for a, t in areas(lambda t: (t.get('highway') in ('pedestrian', 'footway') and t.get('area') == 'yes') or t.get('place') == 'square' or t.get('area:highway') in ('footway', 'pedestrian'))])
rel = P([a for a, t in areas(lambda t: t.get('landuse') in ('grass', 'meadow', 'village_green', 'flowerbed', 'recreation_ground') or t.get('leisure') in ('park', 'garden', 'golf_course') or t.get('natural') == 'grassland')])
mato = P([a for a, t in areas(lambda t: t.get('natural') in ('scrub', 'heath') or t.get('landuse') in ('brownfield', 'greenfield', 'construction', 'farmland', 'allotments'))])
bosque = P([a for a, t in areas(lambda t: t.get('natural') == 'wood' or t.get('landuse') == 'forest')])
campo = areas(lambda t: t.get('leisure') in ('pitch', 'playground', 'track')); campoP = P([a for a, t in campo])
agua = P([a for a, t in areas(lambda t: t.get('natural') == 'water' or t.get('waterway') == 'riverbank' or t.get('leisure') == 'swimming_pool' or t.get('amenity') == 'fountain')])
if D.get('water'):
    w = np.array(D['water']).reshape(-1, 3, 2) if len(D['water']) % 6 == 0 else None
    if w is not None: agua = agua.union(P([Polygon(q).buffer(0.05) for q in w]))
betao = P([a for a, t in areas(lambda t: t.get('landuse') in ('industrial', 'commercial', 'retail', 'railway') or t.get('amenity') in ('school', 'fuel', 'marketplace', 'hospital', 'university', 'fire_station', 'bus_station'))])
# separadores estreitos entre faixas (nao sao passeio)
sepz = pav.buffer(3.6).buffer(-3.6).difference(pav) if not BAIXA else pav.buffer(2).buffer(-2).difference(pav)
sepz = P([g for g in getattr(sepz, 'geoms', [sepz]) if g.area > 0.6 and g.area / max(g.length, 1) > 0.18])
lanc = pav.union(parque).buffer(0.17, join_style=1, quad_segs=3)
MAT = [('agua', 9, agua.difference(BU)), ('asf_sett', 1, sett), ('asfalto', 0, pav), ('parque', 2, parque), ('escadas', 11, escP), ('lancil', 12, lanc.difference(BUf)), ('separador', 13, sepz), ('ciclo', 14, ciclo), ('campo', 8, campoP), ('passeio', 3, pas), ('caminho', 4, cam), ('terra', 6, terra), ('praca', 7, ped), ('bosque', 6, bosque), ('mato', 6, mato), ('relva', 5, rel), ('betao', 10, betao)]
OFF = {0: 0, 1: 0, 2: 0, 3: 14, 4: 10, 5: 9, 6: 7, 7: 14, 8: 9, 9: -60, 10: 9, 11: 10, 12: 14, 13: 16, 14: 12, 15: 0}
DEF = 7 if BAIXA else 5
print('camadas', {n: round(g.area) for n, _, g in MAT})
MAT = [(n, m, shapely.set_precision(g.intersection(CLIP).simplify(0.03 if m != 9 else 0.3), 0.01)) for n, m, g in MAT]
# passadeiras: rebaixar o passeio
cross = [N[n][:2] for r in gnd for n in r['n'] if N[n][2].get('highway') == 'crossing' or N[n][2].get('crossing') not in (None, 'no')]
cross = list({(round(a, 1), round(b, 1)) for a, b in cross}); ct = STRtree([Point(c) for c in cross]) if cross else None
# ------------------------------------------------------------------ raster (regras, alturas, colisoes)
RS = 0.5; rx, rz = int((x1 - x0) / RS), int((z1 - z0) / RS); gx, gz = np.meshgrid(x0 + (np.arange(rx) + .5) * RS, z0 + (np.arange(rz) + .5) * RS)
ras = np.full((rz, rx), DEF, 'u1')
def pinta(g, v):
    for q in getattr(g, 'geoms', [g]):
        if q.is_empty or q.area == 0: continue
        a, b, c, d = q.bounds; i0, i1 = max(0, int((a - x0) / RS)), min(rx, int((c - x0) / RS) + 2); j0, j1 = max(0, int((b - z0) / RS)), min(rz, int((d - z0) / RS) + 2)
        if i1 <= i0 or j1 <= j0: continue
        if (i1 - i0) * (j1 - j0) > 60000:  # poligonos enormes: desenhados (muito mais rapido do que testar ponto a ponto)
            from PIL import Image, ImageDraw
            im = Image.new('L', (i1 - i0, j1 - j0)); dr = ImageDraw.Draw(im); f = lambda c: [((a - x0) / RS - i0 - .5, (b - z0) / RS - j0 - .5) for a, b in c]
            dr.polygon(f(q.exterior.coords), fill=1)
            for h in q.interiors: dr.polygon(f(h.coords), fill=0)
            m = np.asarray(im) > 0
        else: shapely.prepare(q); m = shapely.contains_xy(q, gx[j0:j1, i0:i1], gz[j0:j1, i0:i1])
        ras[j0:j1, i0:i1][m] = v
for n, m, g in reversed(MAT): pinta(g, m)
for p, b in bld: pinta(p, 15)
corredor = P([r['ln'].buffer(1.15) for r in gnd]); ras_b = ras == 15; pinta(corredor.intersection(BU.buffer(.5)), 0); print('cantos de predios aliviados', int((ras_b & (ras == 0)).sum() * RS * RS), 'm2')
if not passa.is_empty: pinta(passa, 0)
# ------------------------------------------------------------------ triangulacao por blocos
CH = 100; chunks = []
allg = [g for _, _, g in MAT] + [shapely.set_precision(p, 0.01) for p, _ in bld]; at = STRtree(allg)
PR = [(m, g) for _, m, g in MAT]
for _, g in PR: shapely.prepare(g)
def tri_bloco(cx, cz):
    bx = box(cx, cz, min(cx + CH, x1), min(cz + CH, z1)); L = [bx.boundary]
    for i in at.query(bx):
        g = allg[i].intersection(bx)
        for q in getattr(g, 'geoms', [g]):
            if q.geom_type == 'Polygon' and q.area > 0.02: L.append(q.boundary)
    U = shapely.set_precision(unary_union(L), 0.01); U = unary_union(U); idx = {}; pt = []; sg = set()
    def vid(p):
        k = (round(p[0] * 100), round(p[1] * 100))
        if k not in idx: idx[k] = len(pt); pt.append((k[0] / 100, k[1] / 100))
        return idx[k]
    for l in getattr(U, 'geoms', [U]):
        if l.geom_type != 'LineString': continue
        c = list(l.coords)
        for a, b in zip(c, c[1:]):
            if b < a: a, b = b, a
            d = math.dist(a, b); k = max(1, math.ceil(d / 7)); prev = vid(a)
            for j in range(1, k + 1):
                v = vid((a[0] + (b[0] - a[0]) * j / k, a[1] + (b[1] - a[1]) * j / k))
                if v != prev: sg.add((min(prev, v), max(prev, v)))
                prev = v
    t = None
    for op in ('pq12YYa22', 'pYYa24', 'pq10a24', 'p') if (cx, cz) not in MAUS else ():
        try: t = triangle.triangulate(dict(vertices=np.array(pt), segments=np.array(sorted(sg))), op); break
        except Exception: pass
    if t is None:  # ultimo recurso: Delaunay dos mesmos pontos (nunca deixar um buraco no chao)
        from scipy.spatial import Delaunay
        q = np.array(pt); t = dict(vertices=q, triangles=Delaunay(q).simplices); print('recurso', cx, cz)
    V = t['vertices']; T = t['triangles']; c = V[T].mean(1); m = np.full(len(T), DEF)
    livre = np.ones(len(T), bool)
    for i in at.query(bx):
        if i >= len(MAT):
            k = shapely.contains_xy(allg[i], c[:, 0], c[:, 1]); m[k] = 15; livre &= ~k
    for mm, g in PR:
        k = livre & shapely.contains_xy(g, c[:, 0], c[:, 1]); m[k] = mm; livre &= ~k
    if not passa.is_empty: k = shapely.contains_xy(passa, c[:, 0], c[:, 1]); m[k & (m == 15)] = 0
    # orientacao
    a = V[T[:, 1]] - V[T[:, 0]]; b = V[T[:, 2]] - V[T[:, 0]]; f = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]; T[f > 0] = T[f > 0][:, ::-1]
    reb = np.zeros(len(V), bool)
    if ct is not None:
        for q in ct.query(bx.buffer(9)): 
            p = cross[q]; reb |= (np.hypot(V[:, 0] - p[0], V[:, 1] - p[1]) < 0) 
    return V, T, m
def b64(a): return base64.b64encode(zlib.compress(a.tobytes(), 9)[2:-4]).decode()
bl = [(x, z) for z in np.arange(z0, z1, CH) for x in np.arange(x0, x1, CH)]
from concurrent.futures import ProcessPoolExecutor
MAUS = set()  # blocos em que a biblioteca de triangulos estoira: Delaunay simples
def faz(c, mau=False):
    if mau: MAUS.add(c)
    r = tri_bloco(*c)
    if r is None: return None
    V, T, m = r; cx, cz = c; O = {'x': cx, 'z': cz, 'g': {}}; nt = 0
    for mm in np.unique(m):
        if mm == 15: continue
        t = T[m == mm]; u, iv = np.unique(t, return_inverse=True); O['g'][int(mm)] = [b64(np.round((V[u] - [cx, cz]) * 100).astype('<i2')), b64(iv.astype('<u2'))]; nt += len(t)
    # lancis: arestas entre materiais de alturas diferentes
    E = {}; K = []
    for i, t in enumerate(T):
        for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])): 
            j = E.pop((b, a), None)
            if j is None: E[(a, b)] = i; continue
            p, q = m[i], m[j]
            if p == 15 or q == 15: continue
            h1, h2 = OFF[int(p)], OFF[int(q)]
            if h1 == h2: continue
            if h1 > h2: K.append((*V[a], *V[b], h1, h2, p))
            else: K.append((*V[b], *V[a], h2, h1, q))
    if K: K = np.array(K); K[:, 0:4:2] -= cx; K[:, 1:4:2] -= cz; K[:, :4] *= 100; O['k'] = b64(np.round(K).astype('<i2'))
    O['n'] = nt; return O
from concurrent.futures.process import BrokenProcessPool
import signal, tempfile, pickle
TMPB = tempfile.mkdtemp()
def guarda(a):
    """um bloco, com limite de tempo: se a biblioteca de triangulos estoirar ou encravar, morre so este processo"""
    c, mau = a; f = f'{TMPB}/{c[0]:.0f}_{c[1]:.0f}'; open(f + '.a', 'w').close(); signal.signal(signal.SIGALRM, signal.SIG_DFL); signal.alarm(0 if mau else 25); r = faz(c, mau); signal.alarm(0); pickle.dump(r, open(f + '.t', 'wb')); os.replace(f + '.t', f + '.p'); os.remove(f + '.a')
def corre(L):
    maus = set()
    while True:
        F = [c for c in L if not os.path.exists(f'{TMPB}/{c[0]:.0f}_{c[1]:.0f}.p')]
        if not F: break
        try:
            with ProcessPoolExecutor(4) as ex: list(ex.map(guarda, [(c, c in maus) for c in F]))
        except BrokenProcessPool:
            for c in F:
                f = f'{TMPB}/{c[0]:.0f}_{c[1]:.0f}.a'
                if os.path.exists(f): os.remove(f); maus.add(c); print('bloco problematico', c)
    return [pickle.load(open(f'{TMPB}/{c[0]:.0f}_{c[1]:.0f}.p', 'rb')) for c in L]
chunks = [c for c in corre(bl) if c]
print('blocos', len(chunks), 'triangulos', sum(c['n'] for c in chunks))
# ------------------------------------------------------------------ grafo das ruas
nid = {}; nodes = []
def no(n):
    if n not in nid: nid[n] = len(nodes); nodes.append([round(N[n][0], 2), round(N[n][1], 2)])
    return nid[n]
names = sorted({r['nome'] for r in roads}); ni = {n: i for i, n in enumerate(names)}
ways = [dict(n=[no(n) for n in r['n']], nm=ni[r['nome']], c=r['c'] + ('_l' if r['link'] else ''), w=round(r['w'], 2), lf=r['lf'], lb=r['lb'], ow=int(r['ow']), v=r['v'], sf=r['sf'], rb=int(r['rb']), br=int(r['br']), tn=int(r['tun']), ly=r['lay'], tl=r['tl'], d=r['dest'], sv=r['svc'], ac=r['acc'], **({'pd': 1} if r['pd'] else {}), **({'be': 1} if r['be'] else {}), **({'mao': 1} if r.get('mao') else {})) for r in roads]
tagn = lambda f: [nid[n] for n in nid if f(N[n][2])]
sinais = tagn(lambda t: t.get('highway') == 'traffic_signals' or t.get('crossing') == 'traffic_signals' or t.get('crossing:signals') == 'yes'); stops = tagn(lambda t: t.get('highway') == 'stop'); ced = tagn(lambda t: t.get('highway') == 'give_way'); passn = tagn(lambda t: t.get('highway') == 'crossing' or t.get('crossing') not in (None, 'no', 'unmarked'))
# ------------------------------------------------------------------ marcas no pavimento
M = []  # quads brancos: 8 coords (cm no mundo)
def quad(p, d, l, w): 
    n = (-d[1], d[0]); q = [(p[0] + d[0] * a + n[0] * b, p[1] + d[1] * a + n[1] * b) for a, b in ((0, -w / 2), (l, -w / 2), (l, w / 2), (0, w / 2))]; M.append([c for v in q for c in v])
deg = collections.Counter(); jr_ = collections.defaultdict(float); rin = collections.defaultdict(set)
for r in gnd:
    for i, n in enumerate(r['n']): deg[n] += 1 if i in (0, len(r['n']) - 1) else 2; rin[n].add(r['id']); jr_[n] = max(jr_[n], r['w'])
cruz = [n for n in deg if deg[n] >= 3]; jz = P([Point(N[n][:2]).buffer(jr_[n] / 2 + (2.6 if len(rin[n]) > 1 else .1), quad_segs=4) for n in cruz])
czebra = P([Point(N[n][:2]).buffer(3.4, quad_segs=3) for n in deg if N[n][2].get('highway') == 'crossing' and N[n][2].get('crossing') != 'unmarked'])
semm = jz.union(czebra); smL = list(getattr(semm, 'geoms', [semm])); smT = STRtree(smL); czb4 = czebra.buffer(4); shapely.prepare(czb4)
def risca(ln, w, tr=None, off0=0):
    k = smT.query(ln); g = ln.difference(unary_union([smL[i] for i in k])) if len(k) else ln
    for q in getattr(g, 'geoms', [g]):
        if q.is_empty or q.length < 1.5: continue
        s = 0; Lq = q.length
        while s < Lq - 0.3:
            e = min(Lq, s + (tr[0] if tr else 4)); a, b = q.interpolate(s), q.interpolate(e); d = math.hypot(b.x - a.x, b.y - a.y)
            if d > 0.2: quad((a.x, a.y), ((b.x - a.x) / d, (b.y - a.y) / d), d + (0 if tr else .02), w)
            s = e + (tr[1] if tr else 0)
def par(ln, d):
    try: q = ln.offset_curve(d) if abs(d) > .01 else ln
    except Exception: return LineString()
    return q
for r in gnd:
    if r['c'] == 'service' or r['ln'].length < 9 or r['pd'] or r['sf'] and r['w'] < 6: continue
    L = r['ln'].simplify(0.05); w = r['w']; rapida = r['c'] in ('trunk', 'motorway', 'primary')
    if r['ow']:
        lw = w / r['lf']
        for i in range(1, r['lf']): risca(par(L, -w / 2 + lw * i), 0.12, (4, 6) if rapida else (3, 4))
    elif w > 5.4:
        lwf = w / (r['lf'] + r['lb']); c = -w / 2 + lwf * r['lb']
        cont = r['lf'] + r['lb'] > 2
        if cont: risca(par(L, c - .12), .12); risca(par(L, c + .12), .12)
        else: risca(par(L, c), 0.12, None if r['v'] > 50 else (3, 4))
        for i in range(1, r['lf']): risca(par(L, c + lwf * i), .12, (3, 4))
        for i in range(1, r['lb']): risca(par(L, c - lwf * i), .12, (3, 4))
    if r['c'] in ('trunk', 'motorway'):
        for s in (-1, 1): risca(par(L, s * (w / 2 - .22)), .15)
zeb = []; par_ = []
for r in gnd:
    c = [N[n][:2] for n in r['n']]
    for i, n in enumerate(r['n']):
        t = N[n][2]; k = t.get('highway')
        if k not in ('crossing', 'traffic_signals', 'stop', 'give_way'): continue
        a, b = c[max(0, i - 1)], c[min(len(c) - 1, i + 1)]; L = math.dist(a, b)
        if L < .1: continue
        d = ((b[0] - a[0]) / L, (b[1] - a[1]) / L); nn = (-d[1], d[0]); p = c[i]
        if k == 'crossing' and r['c'] != 'service' and t.get('crossing') not in ('unmarked', 'no'):
            if any(math.dist(p, z[:2]) < 1 for z in zeb): continue
            K = int(r['w'] / 1.0); zeb.append((round(p[0], 2), round(p[1], 2), round(d[0], 3), round(d[1], 3), round(r['w'], 1)))
            for j in range(K):
                s = -r['w'] / 2 + (j + .5) * r['w'] / K; quad((p[0] + nn[0] * s - d[0] * 2, p[1] + nn[1] * s - d[1] * 2), d, 4, 0.5)
        sg = k in ('traffic_signals', 'stop') or t.get('crossing') == 'traffic_signals'
        if sg or k == 'give_way':
            rc = 3.0 if k == 'crossing' else 0.0
            for dr in ((1,) if r['ow'] else (1, -1)):
                # so do lado de quem chega; semaforo/STOP aplica-se ao sentido que vai para o cruzamento mais perto
                dd = t.get('direction') or t.get('traffic_signals:direction') or t.get('direction:signals')
                if not r['ow'] and ((dd == 'forward' and dr < 0) or (dd == 'backward' and dr > 0)): continue
                w0, w1 = (-r['w'] / 2, r['w'] / 2) if r['ow'] else ((-r['w'] / 2 + r['w'] * r['lb'] / (r['lf'] + r['lb']), r['w'] / 2) if dr > 0 else (-r['w'] / 2, -r['w'] / 2 + r['w'] * r['lb'] / (r['lf'] + r['lb'])))
                b0 = (p[0] - d[0] * dr * (rc + .5) , p[1] - d[1] * dr * (rc + .5)); st = .8 if k == 'give_way' else 99
                s = w0 + .25
                while s < w1 - .3:
                    e = min(w1 - .25, s + (.45 if k == 'give_way' else 3)); quad((b0[0] + nn[0] * s, b0[1] + nn[1] * s), nn, e - s, .4 if k != 'give_way' else .3); s = e + (.35 if k == 'give_way' else 0)
                par_.append((round(b0[0], 2), round(b0[1], 2), round(d[0] * dr, 3), round(d[1] * dr, 3), {'stop': 1, 'give_way': 2}.get(k, 0), nid[n], round(w0, 1), round(w1, 1)))
    # setas das faixas (turn:lanes)
    if r['tl'] and r['ln'].length > 14:
        T = r['tl'].split('|'); lf = r['lf']; L = r['ln']; w = r['w']; base = -w / 2 if r['ow'] else -w / 2 + w * r['lb'] / (r['lf'] + r['lb']); lw = (w / 2 - base) / lf
        for i, tt in enumerate(T[:lf]):
            q = par(L, base + lw * (i + .5))
            if q.is_empty or q.geom_type != 'LineString' or q.length < 12: continue
            s = q.length - 9; a, b = q.interpolate(s), q.interpolate(s + 1); d = (b.x - a.x, b.y - a.y); nn = (-d[1], d[0])
            def tri(p, d, l, w): n = (-d[1], d[0]); M.append([p[0] + n[0] * w / 2, p[1] + n[1] * w / 2, p[0] - n[0] * w / 2, p[1] - n[1] * w / 2, p[0] + d[0] * l, p[1] + d[1] * l, p[0] + d[0] * l, p[1] + d[1] * l])
            quad((a.x, a.y), d, 2.6, .16)
            if 'through' in tt or tt in ('', 'none'): tri((a.x + d[0] * 2.6, a.y + d[1] * 2.6), d, 1.3, .7)
            for sd, sg in (('right', 1), ('left', -1)):
                if sd in tt: p = (a.x + d[0] * 2.0, a.y + d[1] * 2.0); e = (nn[0] * sg, nn[1] * sg); quad(p, e, .6, .3); tri((p[0] + e[0] * .6, p[1] + e[1] * .6), e, .6, 1.0)
# lugares de estacionamento e carros parados
carros = []
for a, t in areas(lambda t: t.get('amenity') == 'parking_space'):
    q = a.minimum_rotated_rectangle
    if q.geom_type != 'Polygon' or not a.within(CLIP): continue
    c = list(q.exterior.coords); e0, e1 = math.dist(c[0], c[1]), math.dist(c[1], c[2]); u = (c[0], c[1]) if e0 > e1 else (c[1], c[2])
    carros.append((a.centroid.x, a.centroid.y, math.atan2(u[1][0] - u[0][0], u[1][1] - u[0][1])))
for l_ in list(a for a, t in areas(lambda t: t.get('amenity') == 'parking_space')):
    c = list(l_.simplify(.1).exterior.coords)
    for a, b in zip(c, c[1:]):
        d = math.dist(a, b)
        if 1 < d < 9 : quad(a, ((b[0] - a[0]) / d, (b[1] - a[1]) / d), d, .1)
npk = len(carros)
def fila(L, dist, v, lado):
    """carros ao longo de uma linha; lado = +1 direita"""
    st = {'parallel': 5.6, 'perpendicular': 2.5, 'diagonal': 3.1}[v]; s = st / 2 + 1
    while s < L.length - st / 2 - 1:
        a, b = L.interpolate(s - .3), L.interpolate(s + .3); d = math.hypot(b.x - a.x, b.y - a.y); d = ((b.x - a.x) / d, (b.y - a.y) / d); n = (-d[1] * lado, d[0] * lado); p = ((a.x + b.x) / 2 + n[0] * dist, (a.y + b.y) / 2 + n[1] * dist)
        ang = math.atan2(d[0], d[1]) + {'parallel': 0 if lado > 0 else math.pi, 'perpendicular': math.pi / 2, 'diagonal': math.pi / 3}[v]
        if v != 'parallel': e = (p[0] - n[0] * 2.4 - d[0] * st / 2, p[1] - n[1] * 2.4 - d[1] * st / 2); quad(e, n, 4.6, .1)
        carros.append((*p, ang)); s += st
for q, r, s, v in estac: fila(shapely.ops.substring(r['ln'], 8, r['ln'].length - 8), r['w'] / 2 + {'parallel': 1.05, 'diagonal': 2.2, 'perpendicular': 2.4}[v], v, 1 if s == 'right' else -1)
npf = len(carros)
# parques de superficie sem lugares desenhados: filas dos dois lados dos corredores
sp = P([Point(c[:2]).buffer(3) for c in carros]) if carros else Polygon(); shapely.prepare(parque)
for r in gnd:
    if r['svc'] == 'parking_aisle' and r['ln'].length > 9 and r['ln'].intersects(parkA):
        for sd in (-1, 1): 
            n0 = len(carros); fila(r['ln'], r['w'] / 2 + 2.4, 'perpendicular', sd)
ruas_res = [r for r in gnd if r['c'] in ('residential', 'tertiary', 'unclassified') and not r['pk'] and r['ln'].length > 25 and not r['rb']]
def bom(c, res=False):
    p = Point(c[:2]); i, j = int((c[0] - x0) / RS), int((c[1] - z0) / RS)
    if not (0 <= i < rx and 0 <= j < rz) or ras[j, i] in (15, 9, 11): return False
    k = ras[max(0, j - 1):j + 2, max(0, i - 1):i + 2]
    return not (k == 15).any() and (ras[j, i] == 2 or shapely.contains(parkA, p) or res)
carros = [c for i, c in enumerate(carros) if i < npk or bom(c)]
shapely.prepare(parkA); jz2 = jz.buffer(4); shapely.prepare(jz2)
n1 = len(carros)
if not BAIXA:
    for r in ruas_res:  # Chelas: muita gente estaciona com meia roda no passeio
        if r['w'] < 5.5 and not r['ow']: continue
        n0 = len(carros); fila(r['ln'], r['w'] / 2 + .55, 'parallel', 1); add = [c for c in carros[n0:] if rng.random() < .55 and not jz2.contains(Point(c[:2])) and not czb4.contains(Point(c[:2])) and ras[min(rz - 1, max(0, int((c[1] - z0) / RS))), min(rx - 1, max(0, int((c[0] - x0) / RS)))] in (3, 12, 0)]; carros[n0:] = add
tc = STRtree([Point(c[:2]) for c in carros]); keepc = []; seen = set()
for i, c in enumerate(carros):
    if not Point(c[:2]).within(CLIP): continue
    if any(j in seen for j in tc.query(Point(c[:2]).buffer(1.9)) if math.dist(c[:2], carros[j][:2]) < 1.9): continue
    seen.add(i)
    if rng.random() < .78: keepc.append([round(c[0], 2), round(c[1], 2), round(c[2], 3)])
print('marcas', len(M), 'passadeiras', len(zeb), 'linhas de paragem', len(par_), 'carros parados', len(keepc), '(lugares reais', npk, ')')
# ------------------------------------------------------------------ mobiliario urbano
def cel(p): 
    i, j = int((p[0] - x0) / RS), int((p[1] - z0) / RS); return ras[j, i] if 0 <= i < rx and 0 <= j < rz else 15
arv = []; vis = set()
def poe(p, h, k): 
    q = (round(p[0] / 1.8), round(p[1] / 1.8))
    if q in vis or cel(p) in (15, 0, 1, 9, 12, 11, 2, 8): return
    vis.add(q); arv.append([round(p[0], 1), round(p[1], 1), round(h, 1), k])
gen = {'Jacaranda': 0, 'Tipuana': 0, 'Olea': 2, 'Ficus': 2, 'Quercus': 2, 'Pinus': 3, 'Cupressus': 3, 'Celtis': 1, 'Platanus': 1, 'Populus': 1, 'Tilia': 1, 'Phoenix': 4, 'Washingtonia': 4}
JT = [(t[0], t[1], t[2]) if len(t) > 2 else (t[0], t[1], 6) for t in D['trees']]; jt = STRtree([Point(t[:2]) for t in JT]) if JT else None
nreal = 0
for v in N.values():
    if v[2].get('natural') == 'tree':
        h = num(v[2].get('height')); 
        if jt is not None and h is None:
            k = jt.nearest(Point(v[:2])); h = JT[k][2] if math.dist(JT[k][:2], v[:2]) < 2.5 else 6.5
        g = v[2].get('genus') or (v[2].get('species') or '').split(' ')[0]; k = gen.get(g, 4 if v[2].get('leaf_type') == 'palm' or 'palm' in str(v[2]).lower() else random.choice([0, 1, 1, 0]) if BAIXA else random.choice([1, 1, 0, 2])); n0 = len(arv); poe(v, max(3.5, min(16, h or 6.5)), k); nreal += len(arv) - n0
for w, t in W.values():
    if t.get('natural') == 'tree_row' and len(pts(w)) > 1:
        L = LineString(pts(w)); s = 2; k = random.choice([0, 1, 1])
        while s < L.length: q = L.interpolate(s); n0 = len(arv); poe((q.x, q.y), 6 + rng.normal(0, .7), k); nreal += len(arv) - n0; s += 7
def semeia(g, dens, hs, ks):
    for q in getattr(g, 'geoms', [g]):
        if q.is_empty: continue
        a, b, c, d = q.bounds; k = int(q.area * dens); shapely.prepare(q)
        for _ in range(k * 3 if k else 0):
            if k <= 0: break
            p = (rng.uniform(a, c), rng.uniform(b, d))
            if shapely.contains_xy(q, *p): poe(p, hs + rng.normal(0, hs * .16), random.choice(ks)); k -= 1
semeia(bosque.intersection(CLIP), 1 / 45, 8, [1, 2, 3, 1]); semeia(rel.intersection(CLIP).difference(pav.buffer(2)), 1 / 420, 7, [1, 1, 0, 2, 3]); semeia(mato.intersection(CLIP), 1 / 700, 5, [2, 1])
if not BAIXA: 
    rest = CLIP.difference(P([BU.buffer(5), pav.buffer(2.5), rel, mato, bosque, campoP, betao, cam])); semeia(rest, 1 / 520, 6.5, [1, 1, 2, 0])
arb = []
def semeia2(g, dens):
    for q in getattr(g, 'geoms', [g]):
        if q.is_empty or q.area < 6: continue
        a, b, c, d = q.bounds; k = max(1, int(q.area * dens)); shapely.prepare(q)
        for _ in range(k):
            p = (rng.uniform(a, c), rng.uniform(b, d))
            if shapely.contains_xy(q, *p) and cel(p) in (5, 6, 13): arb.append([round(p[0], 1), round(p[1], 1), round(float(rng.uniform(.6, 1.5)), 2)])
semeia2(bosque.union(mato).intersection(CLIP), 1 / 60); semeia2(rel.intersection(CLIP), 1 / 260); semeia2(sepz.intersection(CLIP), 1 / 18)
if not BAIXA: semeia2(BU.buffer(2.4).difference(BU.buffer(.8)).intersection(CLIP), 1 / 26)
print('arvores', len(arv), 'mapeadas uma a uma', nreal, 'arbustos', len(arb))
lamps = [[round(v[0], 1), round(v[1], 1), 0] for v in N.values() if v[2].get('highway') == 'street_lamp' and Point(v[:2]).within(CLIP)]; lt = STRtree([Point(l[:2]) for l in lamps] or [Point(1e6, 1e6)]); nl_ = len(lamps)
def rua_dir(p, L): s = L.project(Point(p)); a, b = L.interpolate(max(0, s - .5)), L.interpolate(s + .5); return a, b
for r in gnd:
    if r['c'] == 'service' or r['ln'].length < 16 or not r['ln'].intersects(CLIP): continue
    L = r['ln']; s = rng.uniform(4, 14); lado = 1; passo = 32 if r['c'] in ('trunk', 'primary', 'secondary') else 27
    while s < L.length:
        a, b = L.interpolate(max(0, s - .3)), L.interpolate(min(L.length, s + .3)); d = math.hypot(b.x - a.x, b.y - a.y) or 1; n = (-(b.y - a.y) / d * lado, (b.x - a.x) / d * lado); q = (a.x + n[0] * (r['w'] / 2 + .65), a.y + n[1] * (r['w'] / 2 + .65))
        if cel(q) in (3, 5, 6, 7, 13, 10, 4) and all(math.dist(q, l[:2]) > passo * .6 for l in lamps[-60:]) and Point(q).distance(lt.geometries[lt.nearest(Point(q))]) > 18: lamps.append([round(q[0], 1), round(q[1], 1), round(math.atan2(-n[0], -n[1]), 2)])
        if not r['ow']: lado = -lado
        s += passo
mob = collections.defaultdict(list); K = {'bench': 'banco', 'waste_basket': 'papeleira', 'recycling': 'ecoponto', 'waste_disposal': 'contentor', 'post_box': 'correio', 'fountain': 'chafariz', 'bicycle_parking': 'bicicletas', 'telephone': 'cabine', 'atm': None}
rt = STRtree([r['ln'] for r in gnd])
def vira(p): p = p[:2]; l = gnd[rt.nearest(Point(p))]['ln']; q = l.interpolate(l.project(Point(p))); return round(math.atan2(q.x - p[0], q.y - p[1]), 2)
for v in N.values():
    t = v[2]; 
    if not (x0 < v[0] < x1 and z0 < v[1] < z1): continue
    k = K.get(t.get('amenity')) or {'bollard': 'pilarete'}.get(t.get('barrier')) or {'fire_hydrant': 'boca'}.get(t.get('emergency')) or {'kiosk': 'quiosque'}.get(t.get('shop')) or {'street_cabinet': 'armario'}.get(t.get('man_made')) or ({'information': None}.get(t.get('tourism')))
    if k: mob[k].append([round(v[0], 1), round(v[1], 1), vira(v)])
for b in D.get('bus_stops') or [dict(pos=[round(v[0], 2), round(v[1], 2)], name=v[2].get('name', '')) for v in N.values() if v[2].get('highway') == 'bus_stop']:
    if Point(b['pos']).within(CLIP): mob['paragem'].append([*b['pos'], vira(b['pos']), b['name']])
for b in D.get('metro') or [dict(pos=[round(v[0], 2), round(v[1], 2)], name=v[2].get('name', 'Metro')) for v in N.values() if v[2].get('railway') == 'subway_entrance']:
    if Point(b['pos']).within(CLIP): mob['metro'].append([*b['pos'], vira(b['pos']), b['name']])
mur = []; pvp = [q for c in [(x, z) for x in range(int(x0), int(x1) + 1, 100) for z in range(int(z0), int(z1) + 1, 100)] for q in [box(*c, c[0] + 100, c[1] + 100).intersection(pavm)] if not q.is_empty] if (pavm := pav.buffer(-.4)) is not None else []; pvt = STRtree(pvp)
for w, t in W.values():
    k = {'wall': 1, 'retaining_wall': 1, 'city_wall': 2, 'fence': 0, 'hedge': 3, 'guard_rail': 4, 'handrail': 5}.get(t.get('barrier')); 
    if k is None or len(pts(w)) < 2: continue
    l = LineString(pts(w)).intersection(CLIP); perto = pvt.query(l) if not l.is_empty else []
    if len(perto): l = l.difference(unary_union([pvp[j] for j in perto]))
    for q in getattr(l, 'geoms', [l]):
        if q.geom_type == 'LineString' and q.length > 1: mur.append([k, num(t.get('height')) or {0: 1.6, 1: 1.1, 2: 5, 3: 1.2, 4: .75, 5: 1}[k], [round(c, 2) for p in q.simplify(.08).coords for c in p]])
print('candeeiros', len(lamps), 'reais', nl_, {k: len(v) for k, v in mob.items()}, 'muros', len(mur))
# ------------------------------------------------------------------ edificios
tag = [(a, t) for a, t in areas(lambda t: 'building' in t)]; tb = STRtree([a for a, _ in tag]); bt = STRtree([p for p, _ in bld]); ent = [(v[0], v[1], v[2].get('addr:housenumber', '')) for v in N.values() if 'entrance' in v[2] or ('door' in v[2])]
def telhado(p, h2):
    """telhado de 4 aguas aproximado: a altura cresce com a distancia a parede"""
    P0 = p.buffer(.42, join_style=2, mitre_limit=2); bd = P0.exterior; pt = []; sg = []
    def ring(c, e):
        n = len(pt); c = list(c)[:-1]; pt.extend(c); sg.extend([(n + i, n + (i + 1) % len(c)) for i in range(len(c))])
    if P0.geom_type != 'Polygon': return None
    ring(P0.exterior.coords, 0); holes = []
    for i in P0.interiors: ring(i.coords, 0); holes.append(Polygon(i).representative_point().coords[0])
    full = P0; r = 0; lo, hi = 0, 30
    for _ in range(14):
        m = (lo + hi) / 2
        if full.buffer(-m).is_empty: hi = m
        else: lo = m
    rm = lo; dmax = min(rm * .985, 6.5)
    q = full.buffer(-dmax, join_style=2)
    for g in getattr(q, 'geoms', [q]):
        if g.is_empty: continue
        c = list(g.exterior.simplify(.12).coords)
        if len(c) >= 4 and Polygon(c).is_valid and Polygon(c).area > .02 : ring(c, 0)
        else: pt.append(g.representative_point().coords[0])
    if len(pt) < 4: return None
    try: t = triangle.triangulate({k: np.array(v) for k, v in dict(vertices=pt, segments=sg, holes=holes).items() if len(v)}, 'p')
    except Exception: return None
    V = t['vertices']; T = t['triangles']; dist = np.array([min(bd.distance(Point(v)), *[LineString(i).distance(Point(v)) for i in P0.interiors] or [99]) for v in V]); a = V[T[:, 1]] - V[T[:, 0]]; b = V[T[:, 2]] - V[T[:, 0]]; f = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]; T[f > 0] = T[f > 0][:, ::-1]
    return [int(round(c * 100)) for v, d in zip(V, dist) for c in (v[0], v[1], (min(d, dmax)) * h2)], T.ravel().tolist()
def plano(p):
    pt = []; sg = []; ho = []
    for rg in [p.exterior, *p.interiors]: n = len(pt); c = list(rg.coords)[:-1]; pt += c; sg += [(n + i, n + (i + 1) % len(c)) for i in range(len(c))]
    for i in p.interiors: ho.append(Polygon(i).representative_point().coords[0])
    t = triangle.triangulate({k: np.array(v) for k, v in dict(vertices=pt, segments=sg, holes=ho).items() if len(v)}, 'p'); V, T = t['vertices'], t['triangles']; a = V[T[:, 1]] - V[T[:, 0]]; b = V[T[:, 2]] - V[T[:, 0]]; f = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]; T[f > 0] = T[f > 0][:, ::-1]
    return [int(round(c * 100)) for v in V for c in v], T.ravel().tolist()
B = []; walls = []
for i, (p, b) in enumerate(bld):
    p = shapely.geometry.polygon.orient(p, 1); t = {}
    for j in tb.query(p):
        if tag[j][0].intersection(p).area > .5 * p.area: t = {**tag[j][1], **t}
    h = max(2.6, b['height']); lv = num(t.get('building:levels')); ty = t.get('building', 'yes'); A = p.area; comp_ = 4 * math.pi * A / p.length ** 2
    if ty in ('industrial', 'warehouse', 'retail', 'supermarket', 'hangar', 'garage', 'garages', 'service') or (A > 1400 and h < 13 and not BAIXA): st = 4
    elif ty in ('church', 'cathedral', 'chapel'): st = 5
    elif BAIXA: st = 3 if (h > 26 and A > 600) or ty in ('office', 'hotel') and h > 24 else 1
    elif h < 7.5 and A < 260: st = 2
    elif (h >= 30 and A > 260) or ty == 'office': st = 3
    else: st = 0
    rs = t.get('roof:shape'); inc = (st in (1, 2) and rs != 'flat') or rs in ('hipped', 'gabled') ; O = dict(h=round(h, 1), s=st, l=lv or 0, a=round(A), nm=b.get('name') or t.get('name') or '', c=t.get('building:colour') or b.get('color') or '', ty=ty)
    rgs = [list(r.coords)[:-1] for r in [p.exterior, *p.interiors]]; O['p'] = [[int(round(c * 100)) for v in r for c in v] for r in rgs]
    # vizinhos encostados
    nb = []
    for r in rgs:
        for a, c in zip(r, r[1:] + r[:1]):
            d = math.dist(a, c); hh = 0
            if d > .3:
                n = ((c[1] - a[1]) / d, -(c[0] - a[0]) / d); m = Point((a[0] + c[0]) / 2 + n[0] * .5, (a[1] + c[1]) / 2 + n[1] * .5)
                for j in bt.query(m):
                    if j != i and bld[j][0].contains(m): hh = max(hh, bld[j][1]['height'])
            nb.append(round(hh, 1)); walls.append((i, len(nb) - 1, a, c))
    O['v'] = nb; ro = None
    if inc and A < 1500: ro = telhado(p, .52)
    O['i'] = 1 if ro else 0; O['r'] = ro or plano(p); B.append(O)
wt = STRtree([LineString([a, c]) for _, _, a, c in walls]); lj = 0
def na_parede(p, mx):
    k = None; bd = mx
    for j in wt.query(Point(p).buffer(mx)):
        i, e, a, c = walls[j]
        if B[i]['v'][e] > 0 or math.dist(a, c) < 2: continue
        d = wt.geometries[j].distance(Point(p))
        if d < bd: bd = d; k = (i, e, wt.geometries[j].project(Point(p)))
    return k
for s in D['shops']:
    k = na_parede(s['pos'], 16)
    if k: B[k[0]].setdefault('lj', []).append([k[1], round(k[2], 1), s['name'], s['cat']]); lj += 1
ne = 0
for e in ent:
    k = na_parede(e[:2], 1.5)
    if k: B[k[0]].setdefault('pt', []).append([k[1], round(k[2], 1), e[2]]); ne += 1
print('estilos', collections.Counter(b['s'] for b in B), 'inclinados', sum(b['i'] for b in B), 'lojas', lj, 'portas reais', ne)
# ------------------------------------------------------------------ alturas, pontes, eletricos, lugares
te = D['terrain']; H = np.fromfile(os.path.join(os.path.dirname(os.path.abspath(src)), te['file'].replace('res://', '')), '<f4').reshape(te['nz'], te['nx']); s = te['step']
i0, i1 = max(0, int((x0 - 40 - te['x0']) / s)), min(te['nx'], int((x1 + 40 - te['x0']) / s) + 2); j0, j1 = max(0, int((z0 - 40 - te['z0']) / s)), min(te['nz'], int((z1 + 40 - te['z0']) / s) + 2); H = H[j0:j1, i0:i1]
q = np.round(H * 100).astype('<i4'); dq = np.diff(q, axis=1, prepend=0).astype('<i2') if abs(np.diff(q, axis=1)).max() < 32000 else None
q0 = np.round(H[:, :1] * 100).astype('<i2'); dq = np.concatenate([q0, np.diff(q, axis=1).astype('<i2')], 1)
tram = []
for w, t in W.values():
    if t.get('railway') == 'tram' and len(pts(w)) > 1:
        l = LineString(pts(w)).intersection(CLIP)
        for g in getattr(l, 'geoms', [l]):
            if g.geom_type == 'LineString' and g.length > 2: tram.append([round(c, 2) for p in g.coords for c in p])
rails = []
for w, t in W.values():
    if t.get('railway') in ('rail', 'subway') and t.get('tunnel') != 'yes' and int(num(t.get('layer'), 0) or 0) >= 0 and len(pts(w)) > 1:
        l = LineString(pts(w)).intersection(CLIP)
        for g in getattr(l, 'geoms', [l]):
            if g.geom_type == 'LineString' and g.length > 2: rails.append([round(c, 2) for p in g.coords for c in p])
pp = [[round(c, 2) for p in l.coords for c in p] + [] for l, _ in []]
passadicos = [[larg(t), [round(c, 2) for n in pts(w) for c in n]] for w, t in W.values() if t.get('highway') in FT and 'bridge' in t and len(pts(w)) > 1 and LineString(pts(w)).intersects(CLIP)]
campos = [[t.get('leisure'), t.get('sport', ''), [round(c, 1) for p in list(a.simplify(.2).exterior.coords)[:-1] for c in p]] for a, t in campo if a.geom_type == 'Polygon' and a.within(CLIP)]
esco = [[round(w, 1), [round(c, 2) for p in l.coords for c in p]] for l, w in esc]
mon = [m for m in D.get('monuments', []) if Point(m['pos']).within(CLIP)]
J = dict(baixa=int(BAIXA), lim=[x0, z0, x1, z1], ter=dict(x0=te['x0'] + i0 * s, z0=te['z0'] + j0 * s, s=s, nx=i1 - i0, nz=j1 - j0, d=b64(dq)), ras=dict(s=RS, nx=rx, nz=rz, d=b64(ras)), ch=chunks, no=nodes, nomes=names, ruas=ways, sinais=sinais, stops=stops, ced=ced, passn=passn, zebras=zeb, paragens_l=par_, marcas=b64(np.round((np.array(M) - np.tile([x0, z0], 4)) * 25).astype('<u2')), nm=len(M), carros=keepc, arv=arv, arb=arb, cand=lamps, mob=mob, muros=mur, ed=B, tram=tram, rails=rails, passadicos=passadicos, campos=campos, escadas=esco, mon=mon, lug=[p for p in D['places'] if Point(p['pos']).within(CLIP)], telheiros=[[round(c, 1) for p in list(a.exterior.coords)[:-1] for c in p] for a, t in roofonly if a.geom_type == 'Polygon' and a.within(CLIP)])
raw = json.dumps(J, separators=(',', ':'), ensure_ascii=False).encode(); z = zlib.compress(raw, 9); open(out, 'wb').write(z); print('saida', len(raw) // 1024, 'KB ->', len(z) // 1024, 'KB')
