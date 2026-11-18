#!/usr/bin/env python3
"""
Converte um ficheiro .osm (OpenStreetMap, formato XML) num JSON simples
com ruas e edificios em METROS, pronto a carregar no Godot.

Uso:
    python3 osm_to_json.py lisboa.osm lisboa.json

Notas:
- Usa so a biblioteca standard do Python (nao precisa de instalar nada).
- Eixos: x = Este, z = Sul (no Godot, -Z aponta para Norte, por isso o
  mapa fica com o Norte "para a frente").
- So le ruas (tag "highway") por onde passam carros e edificios (tag
  "building") desenhados como linhas fechadas. Edificios mais complexos
  (relacoes "multipolygon") sao ignorados nesta primeira versao.
- Dados (c) Contribuidores do OpenStreetMap, licenca ODbL. Mantem sempre
  a atribuicao no jogo: "(c) OpenStreetMap contributors".
"""
import json
import math
import sys
import xml.etree.ElementTree as ET

# Tipos de via por onde passam carros -> largura aproximada em metros.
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

DEFAULT_BUILDING_HEIGHT = 14.0   # metros, se nao houver dados
METERS_PER_LEVEL = 3.2           # metros por piso


def parse_float(value, default=None):
    """Le numeros como '12', '12.5' ou '12 m'. Devolve default se falhar."""
    if value is None:
        return default
    try:
        return float(str(value).lower().replace("m", "").strip().replace(",", "."))
    except ValueError:
        return default


def building_height(tags):
    h = parse_float(tags.get("height"))
    if h and h > 0:
        return h
    levels = parse_float(tags.get("building:levels"))
    if levels and levels > 0:
        return levels * METERS_PER_LEVEL
    return DEFAULT_BUILDING_HEIGHT


def road_width(tags):
    base = ROAD_WIDTHS[tags["highway"]]
    lanes = parse_float(tags.get("lanes"))
    if lanes and lanes > 0:
        # 3 m por faixa; nunca mais estreito que o valor base minimo.
        return max(lanes * 3.0, min(base, 4.0))
    return base


def convert(osm_path):
    nodes = {}   # id -> (lat, lon)
    ways = []    # lista de (refs, tags)

    for _event, elem in ET.iterparse(osm_path, events=("end",)):
        if elem.tag == "node":
            nodes[elem.get("id")] = (float(elem.get("lat")), float(elem.get("lon")))
            elem.clear()
        elif elem.tag == "way":
            refs = [nd.get("ref") for nd in elem.findall("nd")]
            tags = {t.get("k"): t.get("v") for t in elem.findall("tag")}
            ways.append((refs, tags))
            elem.clear()

    if not nodes:
        raise SystemExit("Nao encontrei nenhum no (node) no ficheiro. "
                         "Confirma que descarregaste os dados em formato OSM XML.")

    # Ponto de origem: centro dos dados.
    lats = [p[0] for p in nodes.values()]
    lons = [p[1] for p in nodes.values()]
    lat0 = (min(lats) + max(lats)) / 2.0
    lon0 = (min(lons) + max(lons)) / 2.0
    m_per_deg_lat = 110574.0
    m_per_deg_lon = 111320.0 * math.cos(math.radians(lat0))

    def project(ref):
        lat, lon = nodes[ref]
        x = (lon - lon0) * m_per_deg_lon
        z = -(lat - lat0) * m_per_deg_lat   # Norte = -Z
        return [round(x, 2), round(z, 2)]

    roads = []
    buildings = []
    for refs, tags in ways:
        pts_refs = [r for r in refs if r in nodes]
        if "highway" in tags and tags["highway"] in ROAD_WIDTHS and len(pts_refs) >= 2:
            roads.append({
                "name": tags.get("name", ""),
                "highway": tags["highway"],
                "width": round(road_width(tags), 1),
                "oneway": tags.get("oneway") == "yes",
                "points": [project(r) for r in pts_refs],
            })
        elif "building" in tags and len(pts_refs) >= 4 and pts_refs[0] == pts_refs[-1]:
            pts = [project(r) for r in pts_refs[:-1]]  # tira o ponto repetido do fim
            buildings.append({
                "height": round(building_height(tags), 1),
                "points": pts,
            })

    xs = [p[0] for r in roads for p in r["points"]] + [p[0] for b in buildings for p in b["points"]]
    zs = [p[1] for r in roads for p in r["points"]] + [p[1] for b in buildings for p in b["points"]]
    bounds = {
        "min_x": min(xs) if xs else 0, "max_x": max(xs) if xs else 0,
        "min_z": min(zs) if zs else 0, "max_z": max(zs) if zs else 0,
    }

    return {
        "attribution": "(c) OpenStreetMap contributors (ODbL)",
        "origin": {"lat": lat0, "lon": lon0},
        "bounds": bounds,
        "roads": roads,
        "buildings": buildings,
    }


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        raise SystemExit(1)
    data = convert(sys.argv[1])
    with open(sys.argv[2], "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)
    b = data["bounds"]
    print(f"Ruas: {len(data['roads'])}")
    print(f"Edificios: {len(data['buildings'])}")
    print(f"Area aproximada: {b['max_x'] - b['min_x']:.0f} m x {b['max_z'] - b['min_z']:.0f} m")
    print(f"Escrito em: {sys.argv[2]}")


if __name__ == "__main__":
    main()
