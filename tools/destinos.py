#!/usr/bin/env python3
"""
Acrescenta os DESTINOS reais das placas azuis (tag "destination" do OpenStreetMap) as ruas
de um mapa ja feito, sem refazer o resto (alturas, LiDAR...).

Uso:  python3 destinos.py mapa.json osm_bruto.json
(osm_bruto.json = o JSON da API do OSM juntado por juntar_osm.py)
Cada rua que coincidir ganha "dest": "Norte;Aeroporto" e, se houver, "dest_ref": "A 1;2a circular".
"""
import json
import math
import sys


def main():
    path, raw_path = sys.argv[1], sys.argv[2]
    data = json.load(open(path, encoding="utf-8"))
    raw = json.load(open(raw_path, encoding="utf-8"))["elements"]
    lat0, lon0 = data["origin"]["lat"], data["origin"]["lon"]
    mlat = 110574.0
    mlon = 111320.0 * math.cos(math.radians(lat0))
    nodes = {e["id"]: (e["lat"], e["lon"]) for e in raw if e["type"] == "node" and "lat" in e}

    def proj(lat, lon):
        return ((lon - lon0) * mlon, -(lat - lat0) * mlat)

    # indice das ruas do mapa pelo primeiro e ultimo ponto (arredondados a 1 m)
    index = {}
    for i, r in enumerate(data["roads"]):
        p = r["points"]
        for q in (p[0], p[-1]):
            index.setdefault((round(q[0]), round(q[1])), []).append(i)

    n = 0
    for w in raw:
        if w["type"] != "way":
            continue
        t = w.get("tags", {})
        dest = t.get("destination") or t.get("destination:forward")
        if not dest:
            continue
        if "geometry" in w:
            pts = [proj(g["lat"], g["lon"]) for g in w["geometry"]]
        else:
            pts = [proj(*nodes[k]) for k in w.get("nodes", []) if k in nodes]
        if len(pts) < 2:
            continue
        best = None
        for q in (pts[0], pts[-1]):
            for i in index.get((round(q[0]), round(q[1])), []):
                rp = data["roads"][i]["points"]
                # mesma rua: as pontas coincidem (o conversor pode ter cortado a via em bocados)
                d = min(math.dist(rp[0], pts[0]), math.dist(rp[-1], pts[-1]))
                if best is None or d < best[0]:
                    best = (d, i)
        if best is None or best[0] > 30.0:
            continue
        r = data["roads"][best[1]]
        r["dest"] = dest
        if t.get("destination:ref"):
            r["dest_ref"] = t["destination:ref"]
        n += 1
    print(f"Ruas com destinos das placas azuis: {n}")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))


if __name__ == "__main__":
    main()
