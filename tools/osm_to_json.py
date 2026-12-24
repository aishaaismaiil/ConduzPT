#!/usr/bin/env python3
"""
Converte dados do OpenStreetMap num JSON simples, em METROS, pronto a carregar no Godot.

Uso:
    python3 osm_to_json.py dados.json lisboa.json [agua.json] [--bbox S,W,N,E]

- dados.json: resposta do Overpass em JSON com "out geom" (pergunta em tools/overpass_lisboa.txt,
  que ja traz o rio). Tambem aceita um ficheiro .osm (XML) antigo.
- agua.json (opcional): o rio/mar num ficheiro separado.
- --bbox: recorta tudo a esta caixa (sul, oeste, norte, este).

Eixos: x = Este, z = Sul (no Godot, -Z aponta para Norte).
Precisa de "shapely" (pip install shapely) para a agua e as pracas.
Dados (c) OpenStreetMap contributors, licenca ODbL: manter sempre a atribuicao.
"""
import json
import math
import sys
import xml.etree.ElementTree as ET

try:
    import shapely
    from shapely.geometry import Polygon, LineString, MultiLineString, box
    from shapely.ops import polygonize, unary_union
except ImportError:  # sem shapely: sem agua nem areas, o resto funciona
    shapely = None

# Vias por onde passam carros -> largura aproximada em metros.
ROAD_WIDTHS = {
    "motorway": 14.0, "motorway_link": 7.0,
    "trunk": 12.0, "trunk_link": 7.0,
    "primary": 10.0, "primary_link": 7.0,
    "secondary": 9.0, "secondary_link": 6.5,
    "tertiary": 8.0, "tertiary_link": 6.0,
    "unclassified": 6.5,
    "residential": 6.0,
    "living_street": 5.0,
    "service": 4.0,
}
# Vias so para peoes (desenhadas em calcada, sem carros).
PEDESTRIAN_WIDTHS = {"pedestrian": 8.0}
DEFAULT_SPEED = {"living_street": 20, "service": 30, "residential": 50}
COBBLES = {"sett", "cobblestone", "unhewn_cobblestone", "paving_stones", "stone"}

DEFAULT_BUILDING_HEIGHT = 14.0
METERS_PER_LEVEL = 3.2

COLOR_NAMES = {
    "white": "#ece8de", "yellow": "#e3c46e", "orange": "#d8935a", "red": "#b2523f",
    "pink": "#e2a59a", "blue": "#9fb7cf", "lightblue": "#b3cbe0", "green": "#9db58f",
    "grey": "#a5a5a3", "gray": "#a5a5a3", "beige": "#ddcfae", "brown": "#8a6a52",
    "cream": "#eee2c0", "ochre": "#cc9a4a", "terracotta": "#b4613f", "black": "#3a3a3a",
}


def parse_float(value, default=None):
    if value is None:
        return default
    try:
        return float(str(value).lower().replace("m", "").strip().replace(",", "."))
    except ValueError:
        return default


def parse_color(value):
    if not value:
        return ""
    v = value.strip().lower().replace(" ", "")
    if v.startswith("#") and len(v) in (4, 7):
        if len(v) == 4:
            v = "#" + "".join(ch * 2 for ch in v[1:])
        return v
    return COLOR_NAMES.get(v, "")


def parse_speed(tags):
    v = tags.get("maxspeed", "")
    num = parse_float(v.split(";")[0]) if v else None
    if num and 5 <= num <= 130:
        return int(num)
    if "urban" in v:
        return 50
    return DEFAULT_SPEED.get(tags.get("highway", ""), 50)


def building_height(tags):
    h = parse_float(tags.get("height"))
    if h and h > 0:
        return h
    levels = parse_float(tags.get("building:levels"))
    if levels and levels > 0:
        return levels * METERS_PER_LEVEL + 1.0
    return DEFAULT_BUILDING_HEIGHT


def road_width(tags):
    hw = tags["highway"]
    base = ROAD_WIDTHS.get(hw) or PEDESTRIAN_WIDTHS.get(hw, 6.0)
    lanes = parse_float(tags.get("lanes"))
    if lanes and lanes > 0:
        return max(lanes * 3.0, min(base, 4.0))
    return base


def lane_count(tags):
    n = parse_float(tags.get("lanes"))
    if n and n >= 1:
        return int(n)
    hw = tags.get("highway", "")
    oneway = tags.get("oneway") in ("yes", "1", "true") or tags.get("junction") == "roundabout"
    if hw in ("primary", "trunk", "motorway"):
        return 2 if oneway else 4
    return 1 if oneway else 2


def lanes_dir(tags, d):
    """Faixas num sentido (forward = sentido do desenho da rua)."""
    n = parse_float(tags.get("lanes:" + d))
    if n and n >= 1:
        return int(n)
    total = lane_count(tags)
    oneway = tags.get("oneway") in ("yes", "1", "true") or tags.get("junction") == "roundabout"
    if oneway:
        return total if d == "forward" else 0
    return max(1, total // 2)


# Pontos de interesse que servem de partida/destino (escolas de conducao primeiro).
POI_KINDS = {
    ("amenity", "driving_school"): "escola de condução",
    ("shop", "supermarket"): "supermercado",
    ("shop", "mall"): "centro comercial",
    ("amenity", "fuel"): "bomba de gasolina",
    ("amenity", "hospital"): "hospital",
    ("railway", "station"): "estação",
    ("amenity", "university"): "universidade",
}


SHOP_AMENITY = {"cafe": "cafe", "restaurant": "restaurante", "bar": "bar", "pub": "bar", "fast_food": "restaurante",
                "ice_cream": "cafe", "pharmacy": "farmacia", "bank": "banco", "post_office": "correios",
                "clinic": "clinica", "dentist": "clinica"}
SHOP_FOOD = {"bakery", "pastry", "confectionery", "butcher", "greengrocer", "deli", "wine", "beverages", "seafood"}


def shop_category(tags):
    """Categoria de uma loja/cafe real com nome (para o letreiro), ou None."""
    if not tags.get("name"):
        return None
    a = tags.get("amenity", "")
    if a in SHOP_AMENITY:
        return SHOP_AMENITY[a]
    sh = tags.get("shop", "")
    if not sh:
        return None
    if sh in ("supermarket", "convenience"):
        return "supermercado"
    if sh in SHOP_FOOD:
        return "pastelaria"
    return "loja"


def poi_kind(tags):
    if "escola de condução" in tags.get("name", "").lower():
        return "escola de condução"
    for (k, v), label in POI_KINDS.items():
        if tags.get(k) == v and tags.get("name"):
            return label
    return None


def monument_kind(tags, is_area):
    """column / statue_big / statue_small / bust / fountain, ou None (placas, etc.)."""
    name = tags.get("name", "").lower()
    if tags.get("amenity") == "fountain":
        return "fountain" if (is_area or tags.get("name")) else None
    hist = tags.get("historic", "")
    if hist not in ("monument", "memorial"):
        return None
    mem = tags.get("memorial", "")
    if "arco" in name:
        return None
    if "obelisk" in mem or "column" in mem or "pedro iv" in name:
        return "column"
    if "plaque" in mem or "inscription" == mem or "stele" in mem or mem in ("", "memorial") and hist == "memorial":
        return None
    if "bust" in mem:
        return "bust"
    if hist == "monument" or is_area:
        return "statue_big"
    return "statue_small"


# ------------------------------------------------------------------ leitura

def load_elements(path):
    """Devolve uma lista de elementos ao estilo Overpass JSON (com 'geometry')."""
    if path.endswith(".json"):
        with open(path, encoding="utf-8") as f:
            return json.load(f).get("elements", [])
    nodes = {}
    elements = []
    for _ev, elem in ET.iterparse(path, events=("end",)):
        if elem.tag == "node":
            lat, lon = float(elem.get("lat")), float(elem.get("lon"))
            nodes[elem.get("id")] = (lat, lon)
            tags = {t.get("k"): t.get("v") for t in elem.findall("tag")}
            if tags:
                elements.append({"type": "node", "lat": lat, "lon": lon, "tags": tags})
        elif elem.tag == "way":
            refs = [nd.get("ref") for nd in elem.findall("nd")]
            tags = {t.get("k"): t.get("v") for t in elem.findall("tag")}
            geom = [{"lat": nodes[r][0], "lon": nodes[r][1]} for r in refs if r in nodes]
            elements.append({"type": "way", "tags": tags, "geometry": geom,
                             "closed": len(refs) > 2 and refs[0] == refs[-1]})
            elem.clear()
    return elements


def convert(elements, water_elements, bbox, origem=None):
    if bbox:
        s, w, n, e = bbox
        lat0, lon0 = origem or ((s + n) / 2.0, (w + e) / 2.0)
    else:
        lats = [g["lat"] for el in elements for g in el.get("geometry", [])]
        lons = [g["lon"] for el in elements for g in el.get("geometry", [])]
        lat0 = (min(lats) + max(lats)) / 2.0
        lon0 = (min(lons) + max(lons)) / 2.0
    mlat = 110574.0
    mlon = 111320.0 * math.cos(math.radians(lat0))

    def proj(lat, lon):
        return ((lon - lon0) * mlon, -(lat - lat0) * mlat)

    def r2(p):
        return [round(p[0], 2), round(p[1], 2)]

    if bbox:
        x0, z1 = proj(s, w)
        x1, z0 = proj(n, e)
        clip = (min(x0, x1), min(z0, z1), max(x0, x1), max(z0, z1))
    else:
        clip = None

    def inside(p, margin=0.0):
        if clip is None:
            return True
        return clip[0] - margin <= p[0] <= clip[2] + margin and clip[1] - margin <= p[1] <= clip[3] + margin

    def clip_line(pts):
        """Corta uma linha a caixa; pode devolver varios bocados."""
        if clip is None or shapely is None:
            return [pts]
        ls = LineString(pts)
        cut = ls.intersection(box(*clip))
        if cut.is_empty:
            return []
        parts = [cut] if cut.geom_type == "LineString" else [g for g in getattr(cut, "geoms", []) if g.geom_type == "LineString"]
        return [list(g.coords) for g in parts if g.length > 1.0]

    def tris_of(poly):
        """Triangulos (lista plana x,z,x,z,...) de um poligono, com buracos."""
        out = []
        if poly.is_empty:
            return out
        polys = [poly] if poly.geom_type == "Polygon" else [g for g in getattr(poly, "geoms", []) if g.geom_type == "Polygon"]
        for pg in polys:
            if pg.area < 1.0:
                continue
            for t in shapely.constrained_delaunay_triangles(pg).geoms:
                for c in list(t.exterior.coords)[:3]:
                    out += [round(c[0], 2), round(c[1], 2)]
        return out

    roads, paths, buildings, trams = [], [], [], []
    signals, crossings, stops, trees, places, monuments = [], [], [], [], [], []
    area_polys = {"square": [], "pedestrian": [], "park": []}
    pois = []
    shops = []

    for el in elements:
        tags = el.get("tags", {})
        if el["type"] == "node":
            p = proj(el["lat"], el["lon"])
            if not inside(p):
                continue
            hw = tags.get("highway", "")
            if hw == "traffic_signals":
                signals.append(r2(p))
            elif hw in ("stop", "give_way"):
                stops.append({"pos": r2(p), "kind": hw})
            if hw == "crossing" or "crossing" in tags:
                kind = tags.get("crossing", "")
                if kind in ("zebra", "marked", "uncontrolled", "traffic_signals") or tags.get("crossing_ref") == "zebra":
                    crossings.append(r2(p))
            if tags.get("natural") == "tree":
                trees.append(r2(p))
            pk = poi_kind(tags)
            if pk:
                pois.append({"name": tags["name"], "kind": pk, "pos": r2(p)})
            sc = shop_category(tags)
            if sc:
                shops.append({"name": tags["name"], "cat": sc, "pos": r2(p)})
            if tags.get("place") in ("square", "neighbourhood", "quarter", "suburb") and tags.get("name"):
                places.append({"name": tags["name"], "kind": tags["place"], "pos": r2(p)})
            mk = monument_kind(tags, False)
            if mk:
                monuments.append({"name": tags.get("name", ""), "kind": mk,
                                  "height": parse_float(tags.get("height"), 0.0), "pos": r2(p)})
            continue
        if el["type"] not in ("way", "relation"):
            continue
        geom = el.get("geometry") or []
        pts = [proj(g["lat"], g["lon"]) for g in geom if g]
        closed = el.get("closed", len(pts) > 2 and geom and geom[0] == geom[-1])

        pk = poi_kind(tags)
        if pk and pts:
            c = (sum(q[0] for q in pts) / len(pts), sum(q[1] for q in pts) / len(pts))
            if inside(c):
                pois.append({"name": tags["name"], "kind": pk, "pos": r2(c)})
        sc = shop_category(tags)
        if sc and pts and el["type"] == "way":
            c = (sum(q[0] for q in pts) / len(pts), sum(q[1] for q in pts) / len(pts))
            if inside(c):
                shops.append({"name": tags["name"], "cat": sc, "pos": r2(c)})
        hw = tags.get("highway", "")
        is_area = tags.get("area") == "yes"
        if el["type"] == "way" and hw in ROAD_WIDTHS and not is_area and len(pts) >= 2:
            for part in clip_line(pts):
                roads.append({
                    "name": tags.get("name", ""),
                    "highway": hw,
                    "width": round(road_width(tags), 1),
                    "oneway": tags.get("oneway") in ("yes", "1", "true") or tags.get("junction") == "roundabout",
                    "maxspeed": parse_speed(tags),
                    "surface": "sett" if tags.get("surface", "") in COBBLES else "asphalt",
                    "tram": False,
                    "lanes": lane_count(tags),
                    "lanes_fw": lanes_dir(tags, "forward"),
                    "lanes_bw": lanes_dir(tags, "backward"),
                    "turn_lanes": tags.get("turn:lanes", tags.get("turn:lanes:forward", "")),
                    "roundabout": tags.get("junction") in ("roundabout", "circular"),
                    "points": [r2(q) for q in part],
                })
            continue
        if el["type"] == "way" and hw in PEDESTRIAN_WIDTHS and not (is_area or closed) and len(pts) >= 2:
            for part in clip_line(pts):
                paths.append({"name": tags.get("name", ""), "width": round(road_width(tags), 1),
                              "points": [r2(q) for q in part]})
            continue
        if tags.get("railway") == "tram" and len(pts) >= 2:
            for part in clip_line(pts):
                trams.append([r2(q) for q in part])
            continue
        mk = monument_kind(tags, True)
        if mk and el["type"] == "way" and pts:
            c = (sum(q[0] for q in pts) / len(pts), sum(q[1] for q in pts) / len(pts))
            if inside(c):
                monuments.append({"name": tags.get("name", ""), "kind": mk,
                                  "height": parse_float(tags.get("height"), 0.0), "pos": r2(c)})
            continue
        if ("building" in tags or "building:part" in tags) and el["type"] == "way" and closed and len(pts) >= 4:
            c = (sum(q[0] for q in pts) / len(pts), sum(q[1] for q in pts) / len(pts))
            if not inside(c):
                continue
            if "building:part" in tags and "building" not in tags:
                continue   # as partes ficam para outra versao
            buildings.append({
                "height": round(building_height(tags), 1),
                "h_real": bool(tags.get("height") or tags.get("building:levels")),
                "color": parse_color(tags.get("building:colour")),
                "roof_color": parse_color(tags.get("roof:colour")),
                "name": tags.get("name", ""),
                "points": [r2(q) for q in pts[:-1]],
            })
            continue
        # Areas: pracas, zonas pedonais e jardins
        kind = None
        if tags.get("place") == "square" or (hw == "pedestrian" and (is_area or closed)):
            kind = "square"
        elif tags.get("area:highway") in ("pedestrian", "footway"):
            kind = "pedestrian"
        elif tags.get("leisure") in ("park", "garden") or tags.get("landuse") in ("grass", "recreation_ground"):
            kind = "park"
        if kind and shapely is not None:
            rings = []
            if el["type"] == "relation":
                lines = [LineString([proj(g["lat"], g["lon"]) for g in m.get("geometry", [])])
                         for m in el.get("members", []) if m.get("type") == "way" and len(m.get("geometry", [])) >= 2]
                rings = list(polygonize(lines))
            elif closed and len(pts) >= 4:
                rings = [Polygon(pts)]
            for pg in rings:
                if pg.is_valid and pg.area > 4.0:
                    area_polys[kind].append(pg)
            if tags.get("name") and rings and kind == "square":
                c = rings[0].representative_point()
                places.append({"name": tags["name"], "kind": "square", "pos": r2((c.x, c.y))})

    # Agua (rio Tejo): linhas de costa / margens -> poligono recortado a caixa.
    water_tris = []
    if water_elements and shapely is not None and clip is not None:
        lines = []
        polys = []
        for el in water_elements:
            if el["type"] == "way":
                g = [proj(q["lat"], q["lon"]) for q in el.get("geometry", []) if q]
                if len(g) >= 2:
                    lines.append(LineString(g))
            elif el["type"] == "relation":
                for m in el.get("members", []):
                    g = [proj(q["lat"], q["lon"]) for q in (m.get("geometry") or []) if q]
                    if len(g) >= 2:
                        lines.append(LineString(g))
        frame = box(*clip)
        # Corta a caixa pelas margens e fica com os bocados que sao agua.
        pieces = list(polygonize(unary_union(lines + [frame.exterior])))
        for pc in pieces:
            if not pc.within(frame.buffer(1.0)):
                continue
            pt = pc.representative_point()
            # um ponto esta na agua se uma linha para sul (rumo ao rio) cruza as margens um numero par de vezes
            # e o bocado toca no limite sul da caixa (o Tejo fica a sul da Baixa)
            if pc.bounds[3] >= clip[3] - 1.0 and pc.area > 2000.0:
                ray = LineString([(pt.x, pt.y), (pt.x, clip[3] + 5000.0)])
                hits = 0
                for ln in lines:
                    inter = ray.intersection(ln)
                    if not inter.is_empty:
                        hits += len(getattr(inter, "geoms", [inter]))
                if hits % 2 == 0:
                    polys.append(pc)
        if polys:
            water = unary_union(polys)
            water_tris = tris_of(water)

    areas = []
    for kind, lst in area_polys.items():
        if not lst:
            continue
        merged = unary_union(lst)
        if clip is not None:
            merged = merged.intersection(box(*clip))
        t = tris_of(merged)
        if t:
            areas.append({"kind": kind, "tris": t})

    # Nomes repetidos: fica so o primeiro
    seen = set()
    uniq = []
    # escolas de conducao e outros pontos de interesse ficam primeiro na lista
    # Lugares acrescentados a mao (tools/lugares_extra.json): ficam no meio da rua indicada
    import os
    extra_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "lugares_extra.json")
    if os.path.exists(extra_path):
        with open(extra_path, encoding="utf-8") as f:
            for ex in json.load(f):
                pos = None
                if "street" in ex:
                    cands = [r for r in roads if r["name"] == ex["street"]]
                    if cands:
                        r = max(cands, key=lambda q: len(q["points"]))
                        pos = r["points"][len(r["points"]) // 2]
                if pos is not None:
                    pois.append({"name": ex["name"], "kind": ex.get("kind", ""), "pos": pos})
    order = {"centro de exames": 0, "escola de condução": 1}
    pois.sort(key=lambda q: order.get(q["kind"], 2))
    for pl in pois + places:
        if pl["name"].split(" ")[0] in ("Beco", "Pátio", "Rua", "Travessa", "Calçada", "Escadinhas"):
            continue
        if pl["name"] in seen:
            continue
        seen.add(pl["name"])
        uniq.append(pl)

    xs = [p[0] for r in roads for p in r["points"]] + [p[0] for b in buildings for p in b["points"]]
    zs = [p[1] for r in roads for p in r["points"]] + [p[1] for b in buildings for p in b["points"]]
    if clip is not None:
        bounds = {"min_x": round(clip[0], 2), "max_x": round(clip[2], 2), "min_z": round(clip[1], 2), "max_z": round(clip[3], 2)}
    else:
        bounds = {"min_x": min(xs), "max_x": max(xs), "min_z": min(zs), "max_z": max(zs)}

    return {
        "attribution": "(c) OpenStreetMap contributors (ODbL)",
        "origin": {"lat": lat0, "lon": lon0},
        "bounds": bounds,
        "roads": roads,
        "paths": paths,
        "buildings": buildings,
        "trams": trams,
        "signals": signals,
        "crossings": crossings,
        "stops": stops,
        "trees": trees,
        "places": uniq,
        "monuments": monuments,
        "shops": shops,
        "areas": areas,
        "water": water_tris,
    }


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    bbox = origem = None
    if "--origem" in sys.argv:  # lat,lon: para um mapa novo ficar nas mesmas coordenadas de outro
        txt = sys.argv[sys.argv.index("--origem") + 1]
        origem = tuple(float(v) for v in txt.split(","))
        args = [a for a in args if a != txt]
    if "--bbox" in sys.argv:
        bbox = [float(v) for v in sys.argv[sys.argv.index("--bbox") + 1].split(",")]
        args = [a for a in args if a != sys.argv[sys.argv.index("--bbox") + 1]]
    if len(args) < 2:
        print(__doc__)
        raise SystemExit(1)
    elements = load_elements(args[0])
    if len(args) > 2:
        water = load_elements(args[2])
    else:
        # um so ficheiro (tools/overpass_lisboa.txt traz tudo): separa a agua do resto
        is_water = lambda el: el.get("type") != "node" and el.get("tags", {}).get("natural") in ("coastline", "water")
        water = [el for el in elements if is_water(el)]
        elements = [el for el in elements if not is_water(el)]
    data = convert(elements, water, bbox, origem)
    with open(args[1], "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    b = data["bounds"]
    print(f"Ruas: {len(data['roads'])}  Pedonais: {len(data['paths'])}  Edificios: {len(data['buildings'])}")
    print(f"Semaforos: {len(data['signals'])}  Passadeiras: {len(data['crossings'])}  STOP/cedencia: {len(data['stops'])}")
    print(f"Lojas e cafes reais: {len(data['shops'])}")
    print(f"Arvores: {len(data['trees'])}  Elétrico: {len(data['trams'])}  Lugares: {len(data['places'])}  Monumentos: {len(data['monuments'])}")
    print(f"Areas: {[(a['kind'], len(a['tris']) // 6) for a in data['areas']]}  Agua: {len(data['water']) // 6} triangulos")
    print(f"Area: {b['max_x'] - b['min_x']:.0f} m x {b['max_z'] - b['min_z']:.0f} m -> {args[1]}")


if __name__ == "__main__":
    main()
