"""Junta ao mapa as entradas do Metro e as paragens de autocarro reais (OSM).

    python3 tools/metro_paragens.py mapa.json osm_bruto.json [mais mapas...]

osm_bruto.json = o JSON juntado por tools/juntar_osm.py (elements com type/lat/lon/tags).
Escreve data["metro"] = [{"pos": [x, z], "name": ...}] e data["bus_stops"] = [{"pos": [x, z], "name": ...}]
na mesma projecao do osm_to_json.py (origem = data["origin"]).
"""
import sys
import json
import math


def main():
	raw = json.load(open(sys.argv[2]))
	els = raw["elements"] if isinstance(raw, dict) else raw
	nodes = [e for e in els if e.get("type") == "node" and "tags" in e]
	for path in [sys.argv[1]] + sys.argv[3:]:
		data = json.load(open(path))
		lat0 = data["origin"]["lat"]
		lon0 = data["origin"]["lon"]
		mlat = 110574.0
		mlon = 111320.0 * math.cos(math.radians(lat0))
		b = data["bounds"]
		metro, bus = [], []
		seen = set()
		for n in nodes:
			t = n["tags"]
			x = (n["lon"] - lon0) * mlon
			z = -(n["lat"] - lat0) * mlat
			if not (b["min_x"] <= x <= b["max_x"] and b["min_z"] <= z <= b["max_z"]):
				continue
			key = (round(x, 1), round(z, 1))
			if key in seen:
				continue
			seen.add(key)
			name = t.get("name", "")
			if t.get("railway") == "subway_entrance":
				metro.append({"pos": [round(x, 2), round(z, 2)], "name": name})
			elif t.get("highway") == "bus_stop" or (t.get("public_transport") == "platform" and t.get("bus") == "yes"):
				bus.append({"pos": [round(x, 2), round(z, 2)], "name": name})
		data["metro"] = metro
		data["bus_stops"] = bus
		json.dump(data, open(path, "w"), ensure_ascii=False, separators=(",", ":"))
		print(path, "metro:", len(metro), "paragens:", len(bus))


if __name__ == "__main__":
	main()
