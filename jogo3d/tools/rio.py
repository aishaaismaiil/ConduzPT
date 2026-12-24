"""Refaz a agua de um mapa .json a partir da linha de costa do OSM (o rio vem em muitos bocados e a conversao trocava terra por agua).
    python3 rio.py mapa.json 'osm/*.osm'"""
import sys, json, glob, math, numpy as np, shapely
import xml.etree.ElementTree as ET
from shapely.geometry import LineString, Polygon, box, Point
from shapely.ops import unary_union, polygonize, linemerge
from shapely.strtree import STRtree
D = json.load(open(sys.argv[1])); la0, lo0 = D['origin']['lat'], D['origin']['lon']; KX = 111320 * math.cos(math.radians(la0)); B = D['bounds']; bb = box(B['min_x'], B['min_z'], B['max_x'], B['max_z'])
N = {}; W = {}; R = {}
for f in glob.glob(sys.argv[2]):
    for e in ET.parse(f).getroot():
        t = {x.get('k'): x.get('v') for x in e.findall('tag')}
        if e.tag == 'node': N[e.get('id')] = ((float(e.get('lon')) - lo0) * KX, -(float(e.get('lat')) - la0) * 110574)
        elif e.tag == 'way': W[e.get('id')] = ([x.get('ref') for x in e.findall('nd')], t)
        elif e.tag == 'relation' and t.get('natural') == 'water': R[e.get('id')] = [(m.get('ref'), m.get('role')) for m in e.findall('member')]
L = lambda i: [N[n] for n in W[i][0] if n in N]
costa = [LineString(L(i)) for i in W if W[i][1].get('natural') == 'coastline' and len(L(i)) > 1]
print('troços de costa', len(costa), round(sum(c.length for c in costa)), 'm')
faces = list(polygonize(unary_union([bb.boundary] + [c.intersection(bb) for c in costa])))
pt = []
for b in D['buildings']:
    q = np.array(b['points']).reshape(-1, 2); pt.append(Point(q.mean(0)))
tr = STRtree(pt); A = []
for f in faces:
    n = len(tr.query(f, predicate='contains')); print('face', round(f.area), 'predios', n)
    if f.area > 3e4 and n / f.area < 2e-5: A.append(f)
for i, (n, t) in W.items():
    if t.get('natural') == 'water' and n[0] == n[-1] and len(L(i)) > 3: q = Polygon(L(i)).buffer(0).intersection(bb); q.area < 2e5 and A.append(q)
G = unary_union(A).simplify(.15); print('agua', round(G.area), 'm2'); T = []
for g in getattr(G, 'geoms', [G]):
    if g.is_empty or g.geom_type != 'Polygon': continue
    for t in shapely.get_parts(shapely.constrained_delaunay_triangles(g)) if hasattr(shapely, 'constrained_delaunay_triangles') else [q for q in shapely.get_parts(shapely.delaunay_triangles(g.segmentize(40))) if g.contains(q.representative_point())]: T += [round(v, 2) for p in list(t.exterior.coords)[:3] for v in p]
D['water'] = T; json.dump(D, open(sys.argv[1], 'w'), ensure_ascii=False, separators=(',', ':')); print('triangulos', len(T) // 6)
