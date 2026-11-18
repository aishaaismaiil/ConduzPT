#!/usr/bin/env python3
"""
Junta varios ficheiros .osm (XML da API oficial do OpenStreetMap, por exemplo
https://api.openstreetmap.org/api/0.6/map?bbox=...) num so JSON no formato do Overpass
("out geom"), que o osm_to_json.py le.

Uso:
    python3 juntar_osm.py saida.json bocado1.osm bocado2.osm ...

Dados (c) OpenStreetMap contributors (ODbL).
"""
import json
import sys
import xml.etree.ElementTree as ET


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        raise SystemExit(1)
    nodes = {}       # id -> (lat, lon, tags)
    ways = {}        # id -> (refs, tags)
    rels = {}        # id -> (members, tags)
    for path in sys.argv[2:]:
        for _ev, el in ET.iterparse(path, events=("end",)):
            if el.tag == "node":
                tags = {t.get("k"): t.get("v") for t in el.findall("tag")}
                nodes[el.get("id")] = (float(el.get("lat")), float(el.get("lon")), tags)
                el.clear()
            elif el.tag == "way":
                refs = [nd.get("ref") for nd in el.findall("nd")]
                tags = {t.get("k"): t.get("v") for t in el.findall("tag")}
                ways[el.get("id")] = (refs, tags)
                el.clear()
            elif el.tag == "relation":
                mem = [(m.get("type"), m.get("ref"), m.get("role")) for m in el.findall("member")]
                tags = {t.get("k"): t.get("v") for t in el.findall("tag")}
                rels[el.get("id")] = (mem, tags)
                el.clear()

    def geom(refs):
        return [{"lat": nodes[r][0], "lon": nodes[r][1]} for r in refs if r in nodes]

    elements = []
    for nid, (lat, lon, tags) in nodes.items():
        if tags:
            elements.append({"type": "node", "id": int(nid), "lat": lat, "lon": lon, "tags": tags})
    for wid, (refs, tags) in ways.items():
        if not tags:
            continue
        elements.append({"type": "way", "id": int(wid), "tags": tags, "geometry": geom(refs),
                         "closed": len(refs) > 2 and refs[0] == refs[-1]})
    for rid, (mem, tags) in rels.items():
        if tags.get("natural") == "water" or tags.get("place") == "square" or tags.get("type") == "multipolygon":
            members = []
            for typ, ref, role in mem:
                if typ == "way" and ref in ways:
                    members.append({"type": "way", "role": role, "geometry": geom(ways[ref][0])})
            if members:
                elements.append({"type": "relation", "id": int(rid), "tags": tags, "members": members})
    with open(sys.argv[1], "w", encoding="utf-8") as f:
        json.dump({"elements": elements}, f)
    print(f"Nos: {len(nodes)}  Caminhos: {len(ways)}  Relacoes: {len(rels)}  -> {len(elements)} elementos")


if __name__ == "__main__":
    main()
