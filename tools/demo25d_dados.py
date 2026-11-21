"""Extrai um bocado do mapa (ruas, predios, semaforos, passadeiras, arvores, paragens, metro, relevo)
para a demo low-poly no browser (ConduzPT 2.5D).

    python3 tools/demo25d_dados.py exame_chelas.json chelas_alturas.bin cx cz meio_lado saida.js

Escreve `const MAPA = {...};` (coordenadas relativas ao centro, alturas relativas ao ponto mais baixo).
"""
import sys
import json
import struct


def main():
	src, binf, cx, cz, half, out = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5]), sys.argv[6]
	d = json.load(open(src))
	t = d["terrain"]
	nx, nz, x0, z0, step = t["nx"], t["nz"], t["x0"], t["z0"], t["step"]
	raw = open(binf, "rb").read()
	hs = struct.unpack("<%df" % (nx * nz), raw[: nx * nz * 4])

	def h(x, z):
		fx = min(max((x - x0) / step, 0.0), nx - 1.001)
		fz = min(max((z - z0) / step, 0.0), nz - 1.001)
		ix, iz = int(fx), int(fz)
		ax, az = fx - ix, fz - iz
		i = iz * nx + ix
		top = hs[i] * (1 - ax) + hs[i + 1] * ax
		bot = hs[i + nx] * (1 - ax) + hs[i + nx + 1] * ax
		return top * (1 - az) + bot * az

	def inside(p, m=0.0):
		return abs(p[0] - cx) <= half + m and abs(p[1] - cz) <= half + m

	# grelha de relevo de 10 m
	g = 10.0
	n = int(2 * half / g) + 1
	grid = []
	for j in range(n):
		for i in range(n):
			grid.append(h(cx - half + i * g, cz - half + j * g))
	base = min(grid)
	grid = [round(v - base, 2) for v in grid]

	def rel(p):
		return [round(p[0] - cx, 2), round(p[1] - cz, 2)]

	roads = []
	for r in d["roads"]:
		pts = r["points"]
		if not any(inside(p, 60) for p in pts):
			continue
		keep = [rel(p) for p in pts if inside(p, 150)]
		if len(keep) < 2:
			continue
		roads.append({"p": keep, "w": r["width"], "hw": r["highway"], "n": r.get("name", ""),
			"ms": r.get("maxspeed", 50), "ow": bool(r.get("oneway", False)), "rb": bool(r.get("roundabout", False)),
			"ln": r.get("lanes", 1)})
	blds = []
	for b in d["buildings"]:
		pts = b["points"]
		if not all(inside(p, 40) for p in pts):
			continue
		blds.append({"p": [rel(p) for p in pts], "h": round(b["height"], 1)})
	pick = lambda key: [rel(p) for p in d.get(key, []) if inside(p)]
	data = {
		"half": half, "grid": grid, "gn": n, "gs": g,
		"roads": roads, "blds": blds,
		"signals": pick("signals"), "crossings": pick("crossings"),
		"trees": [[round(t3[0] - cx, 2), round(t3[1] - cz, 2), t3[2] if len(t3) > 2 else 6] for t3 in d.get("trees", []) if inside(t3)],
		"stops": [rel(s["pos"]) for s in d.get("bus_stops", []) if inside(s["pos"])],
		"metro": [rel(s["pos"]) for s in d.get("metro", []) if inside(s["pos"])],
		"places": [{"n": p["name"], "p": rel(p["pos"])} for p in d.get("places", []) if inside(p["pos"])],
	}
	open(out, "w").write("const MAPA = " + json.dumps(data, ensure_ascii=False, separators=(",", ":")) + ";\n")
	print("ruas", len(roads), "predios", len(blds), "semaforos", len(data["signals"]), "passadeiras", len(data["crossings"]),
		"arvores", len(data["trees"]), "paragens", len(data["stops"]), "metro", len(data["metro"]), "relevo", n, "x", n,
		"desnivel", round(max(grid), 1), "m")


if __name__ == "__main__":
	main()
