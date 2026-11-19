#!/usr/bin/env python3
"""
Recorta um mapa ja feito (com alturas, LiDAR, lojas, destinos...) numa zona mais pequena.
Uso:  python3 recortar.py mapa.json saida.json cx cz meio_lado [nome]
Ex.:  python3 recortar.py chelas.json exame_chelas.json -408 -50 900
(cx, cz em metros no sistema do mapa; meio_lado = metade do lado do quadrado)
O ficheiro de alturas (.bin) e o mesmo do mapa original (mesmas coordenadas).
"""
import json
import sys


def main():
    src, dst = sys.argv[1], sys.argv[2]
    cx, cz, r = float(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5])
    d = json.load(open(src, encoding="utf-8"))
    x0, x1, z0, z1 = cx - r, cx + r, cz - r, cz + r

    def inside(p):
        return x0 <= p[0] <= x1 and z0 <= p[1] <= z1

    out = dict(d)
    roads = []
    for rd in d["roads"]:
        cur = []
        for p in rd["points"]:
            if inside(p):
                cur.append(p)
            else:
                if len(cur) >= 2:
                    nr = dict(rd); nr["points"] = cur; roads.append(nr)
                cur = []
        if len(cur) >= 2:
            nr = dict(rd); nr["points"] = cur; roads.append(nr)
    out["roads"] = roads
    for key in ("paths", "trams"):
        if key in d:
            res = []
            for ln in d[key]:
                pts = ln["points"] if isinstance(ln, dict) else ln
                keep = [p for p in pts if inside(p)]
                if len(keep) >= 2:
                    if isinstance(ln, dict):
                        nl = dict(ln); nl["points"] = keep; res.append(nl)
                    else:
                        res.append(keep)
            out[key] = res

    def cen(pts):
        return [sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)]

    out["buildings"] = [b for b in d["buildings"] if inside(cen(b["points"]))]
    for key in ("trees", "signals", "crossings"):
        if key in d:
            out[key] = [t for t in d[key] if inside(t)]
    for key in ("stops", "places", "monuments", "shops"):
        if key in d:
            out[key] = [t for t in d[key] if inside(t["pos"])]

    def clip_tris(flat):
        res = []
        for i in range(0, len(flat) - 5, 6):
            c = [(flat[i] + flat[i + 2] + flat[i + 4]) / 3, (flat[i + 1] + flat[i + 3] + flat[i + 5]) / 3]
            if inside(c):
                res += flat[i:i + 6]
        return res

    if "water" in d:
        out["water"] = clip_tris(d["water"])
    if "areas" in d:
        out["areas"] = [dict(a, tris=clip_tris(a["tris"])) for a in d["areas"] if clip_tris(a["tris"])]
    out["bounds"] = {"min_x": x0, "max_x": x1, "min_z": z0, "max_z": z1}
    if len(sys.argv) > 6:
        out["nome"] = sys.argv[6]
    json.dump(out, open(dst, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    print(f"{dst}: {len(roads)} ruas, {len(out['buildings'])} edificios, {len(out.get('places', []))} lugares, "
          f"{len(out.get('signals', []))} semaforos, {len(out.get('shops', []))} lojas")


if __name__ == "__main__":
    main()
