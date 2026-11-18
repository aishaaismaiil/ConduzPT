#!/usr/bin/env python3
"""
Da a cada predio do mapa a sua altura real estimada por satelite (dados abertos 3D-GloBFP,
Che et al. 2024, CC BY 4.0: https://doi.org/10.5194/essd-16-5357-2024), quando o
OpenStreetMap nao tem a altura nem o numero de andares.

Uso:
    python3 alturas_predios.py chelas.json quadricula1.shp [quadricula2.shp ...]

Precisa de: pip install pyshp shapely
"""
import json
import math
import sys

import shapefile
from shapely.geometry import Polygon
from shapely.strtree import STRtree


def main():
    path = sys.argv[1]
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    lat0, lon0 = data["origin"]["lat"], data["origin"]["lon"]
    mlat = 110574.0
    mlon = 111320.0 * math.cos(math.radians(lat0))
    b = data["bounds"]
    lon_min = lon0 + (b["min_x"] - 100) / mlon
    lon_max = lon0 + (b["max_x"] + 100) / mlon
    lat_min = lat0 - (b["max_z"] + 100) / mlat
    lat_max = lat0 - (b["min_z"] - 100) / mlat

    polys, heights = [], []
    for shp in sys.argv[2:]:
        r = shapefile.Reader(shp)
        hi = [fld[0] for fld in r.fields[1:]].index("Height")
        for sr in r.iterShapeRecords():
            x0, y0, x1, y1 = sr.shape.bbox
            if x1 < lon_min or x0 > lon_max or y1 < lat_min or y0 > lat_max:
                continue
            pts = [((lo - lon0) * mlon, -(la - lat0) * mlat) for lo, la in sr.shape.points]
            if len(pts) < 3:
                continue
            pg = Polygon(pts)
            if not pg.is_valid:
                pg = pg.buffer(0)
            if pg.is_empty:
                continue
            polys.append(pg)
            heights.append(float(sr.record[hi]))
    print(f"Predios do satelite na zona: {len(polys)}")
    tree = STRtree(polys)
    changed = 0
    kept = 0
    for bd in data["buildings"]:
        if bd.get("h_real"):
            kept += 1
            continue
        pg = Polygon(bd["points"])
        if not pg.is_valid:
            pg = pg.buffer(0)
        if pg.is_empty or pg.area < 1.0:
            continue
        tot = 0.0
        acc = 0.0
        for k in tree.query(pg):
            inter = pg.intersection(polys[k]).area
            if inter > 0.1 * min(pg.area, polys[k].area):
                tot += inter
                acc += inter * heights[k]
        if tot > 0:
            bd["height"] = round(max(3.0, min(acc / tot, 120.0)), 1)
            changed += 1
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    print(f"{path}: {changed} predios com altura do satelite, {kept} com altura do OpenStreetMap")


if __name__ == "__main__":
    main()
