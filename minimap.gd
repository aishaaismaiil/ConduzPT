extends Control
## Mapa a cores (estilo mapas do telemovel):
##  - pequeno, no canto: o carro sempre a apontar para cima;
##  - tecla J: mapa GRANDE no meio do ecra, com o norte para cima e os nomes das ruas.
## Cores: chao bege, parques verdes, agua azul, ruas brancas (as principais amarelo-torrado),
## percurso a azul forte, destino com um alfinete vermelho, carros do transito a cinzento.

var guide: Node
var radius_m: float = 220.0
var big: bool = false
var road_info: Array = []    # por rua: Vector3(centro x, centro z, raio)
var water_tris: Array = []   # [PackedVector2Array(3 pontos), centro]
var park_tris: Array = []
var bld_info: Array = []     # [PackedVector2Array contorno, centro]
var cached := false

const BG := Color(0.93, 0.91, 0.86)
const PARK := Color(0.72, 0.86, 0.64)
const WATER := Color(0.62, 0.78, 0.93)
const BLD := Color(0.80, 0.78, 0.74)
const ROAD := Color(1.0, 1.0, 1.0)
const ROAD_MAIN := Color(1.0, 0.86, 0.55)
const CASING := Color(0.70, 0.70, 0.70)
const ROUTE := Color(0.20, 0.48, 0.95)


func _cache() -> void:
	cached = true
	road_info.clear()
	for road in guide.roads:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in road["points"]:
			lo = Vector2(minf(lo.x, float(p[0])), minf(lo.y, float(p[1])))
			hi = Vector2(maxf(hi.x, float(p[0])), maxf(hi.y, float(p[1])))
		var c := (lo + hi) / 2.0
		road_info.append(Vector3(c.x, c.y, (hi - lo).length() / 2.0))
	var md: Dictionary = guide.get("map_data")
	# agua: lista plana x, z, x, z ... (3 pontos por triangulo)
	var w = md.get("water", [])
	if w is Array:
		_tris_from_flat(w, water_tris)
	for a in md.get("areas", []):
		if a is Dictionary and str(a.get("kind", "")) in ["park", "grass", "garden", "forest", "wood", "meadow", "pitch", "cemetery"]:
			_tris_from_flat(a.get("tris", []), park_tris)
	for b in md.get("buildings", []):
		var poly := PackedVector2Array()
		for p in b["points"]:
			poly.append(Vector2(float(p[0]), float(p[1])))
		if poly.size() >= 3:
			var cc := Vector2.ZERO
			for v in poly:
				cc += v
			bld_info.append([poly, cc / float(poly.size())])


func _tris_from_flat(flat, out: Array) -> void:
	if not (flat is Array):
		return
	var arr: Array = flat
	var i := 0
	while i + 5 < arr.size():
		var a := Vector2(float(arr[i]), float(arr[i + 1]))
		var b := Vector2(float(arr[i + 2]), float(arr[i + 3]))
		var c := Vector2(float(arr[i + 4]), float(arr[i + 5]))
		out.append([PackedVector2Array([a, b, c]), (a + b + c) / 3.0])
		i += 6


func _draw() -> void:
	if guide == null or guide.car == null:
		return
	if not cached:
		_cache()
	var s := size
	var c := s / 2.0
	var rad := 900.0 if big else radius_m
	var k := minf(s.x, s.y) / 2.0 / rad
	draw_rect(Rect2(Vector2.ZERO, s), BG)

	var cp := Vector2(guide.car.position.x, guide.car.position.z)
	var f := Vector2(0.0, -1.0)   # mapa grande: norte para cima
	if not big:
		var yaw: float = guide.car.rotation.y
		f = Vector2(-sin(yaw), -cos(yaw))   # mapa pequeno: frente do carro para cima
	var r := Vector2(-f.y, f.x)
	var lim := rad * 1.5

	# parques e agua
	for t in park_tris:
		if (t[1] as Vector2).distance_to(cp) < lim + 200.0:
			_tri(t[0], cp, c, f, r, k, PARK)
	for t in water_tris:
		if (t[1] as Vector2).distance_to(cp) < lim + 2000.0:
			_tri(t[0], cp, c, f, r, k, WATER)
	# predios (so o contorno cheio dos que estao perto; leve)
	var bld_lim := minf(lim, 450.0) if big else 0.0   # contornos dos predios so no mapa grande
	for bi in bld_info:
		if (bi[1] as Vector2).distance_to(cp) > bld_lim:
			continue
		var poly: PackedVector2Array = bi[0]
		var pts := PackedVector2Array()
		for p in poly:
			pts.append(_to_screen(p, cp, c, f, r, k))
		pts.append(pts[0])
		draw_polyline(pts, BLD, maxf(1.0, 3.0 * k))

	# ruas: contorno cinzento e depois o miolo branco (ou amarelo nas principais)
	for pass_i in range(2):
		for ri in range(guide.roads.size()):
			var info: Vector3 = road_info[ri]
			if Vector2(info.x, info.y).distance_to(cp) > lim + info.z:
				continue
			var road: Dictionary = guide.roads[ri]
			var wdt: float = float(road.get("width", 6.0))
			var hw := str(road.get("highway", ""))
			var main := wdt >= 9.0 or hw in ["primary", "secondary", "trunk", "motorway", "primary_link", "trunk_link", "motorway_link"]
			var px := maxf(2.0, wdt * k)
			var pts := PackedVector2Array()
			for p in road["points"]:
				pts.append(_to_screen(Vector2(p[0], p[1]), cp, c, f, r, k))
			if pts.size() < 2:
				continue
			if pass_i == 0:
				draw_polyline(pts, CASING, px + 2.0)
			else:
				draw_polyline(pts, ROAD_MAIN if main else ROAD, px)

	# percurso (azul) e destino (alfinete vermelho)
	var route := PackedVector2Array()
	for p in guide.route_pts:
		route.append(_to_screen(p, cp, c, f, r, k))
	if route.size() >= 2:
		draw_polyline(route, ROUTE, 5.0 if big else 4.0)
	var dp := _to_screen(guide.dest_pos, cp, c, f, r, k)
	draw_circle(dp, 7.0, Color(0.85, 0.15, 0.15))
	draw_circle(dp, 3.0, Color(1, 1, 1))

	# zonas armadilha (laranja; cinzento depois de passares)
	for t in guide.get("traps"):
		var tc2: Color = Color(0.6, 0.6, 0.6) if bool(t["said"]) else Color(1.0, 0.55, 0.0)
		var tsp := _to_screen(t["pos"], cp, c, f, r, k)
		draw_circle(tsp, 6.0, Color(1, 1, 1))
		draw_circle(tsp, 4.5, tc2)

	# faltas deste percurso (cruz vermelha)
	for fp in guide.get("fault_marks"):
		var fsp := _to_screen(fp, cp, c, f, r, k)
		draw_line(fsp - Vector2(6, 6), fsp + Vector2(6, 6), Color(0.9, 0.1, 0.1), 3.0)
		draw_line(fsp - Vector2(6, -6), fsp + Vector2(6, -6), Color(0.9, 0.1, 0.1), 3.0)

	# carros do transito
	if guide.traffic != null:
		for tc in guide.traffic.cars:
			draw_circle(_to_screen(tc["pos"], cp, c, f, r, k), 3.0, Color(0.35, 0.35, 0.4))

	# nomes das ruas (so no mapa grande)
	if big:
		var font := get_theme_default_font()
		var done: Dictionary = {}
		for ri in range(guide.roads.size()):
			var road: Dictionary = guide.roads[ri]
			var nm := str(road.get("name", ""))
			if nm == "" or done.has(nm):
				continue
			var info: Vector3 = road_info[ri]
			var mid := Vector2(info.x, info.y)
			if mid.distance_to(cp) > rad * 0.95 or info.z < 40.0:
				continue
			done[nm] = true
			var sp := _to_screen(mid, cp, c, f, r, k)
			draw_string_outline(font, sp, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(1, 1, 1, 0.9))
			draw_string(font, sp, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.2, 0.2, 0.25))
		draw_string(font, Vector2(12.0, 22.0), "MAPA (J para fechar)  -  norte para cima", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.15, 0.15, 0.2))

	# o meu carro: seta vermelha
	var fwd := Vector2(-sin(guide.car.rotation.y), -cos(guide.car.rotation.y))
	var sf := Vector2(fwd.dot(r), -fwd.dot(f)).normalized()
	var sr := Vector2(-sf.y, sf.x)
	var car_shape := PackedVector2Array([c + sf * 10.0, c - sf * 7.0 - sr * 7.0, c - sf * 7.0 + sr * 7.0])
	draw_colored_polygon(car_shape, Color(0.9, 0.15, 0.15))
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.2, 0.2, 0.2, 0.8), false, 2.0)


func _to_screen(p: Vector2, cp: Vector2, c: Vector2, f: Vector2, r: Vector2, k: float) -> Vector2:
	var o := p - cp
	return c + Vector2(o.dot(r), -o.dot(f)) * k


func _tri(t: PackedVector2Array, cp: Vector2, c: Vector2, f: Vector2, r: Vector2, k: float, col: Color) -> void:
	var a := _to_screen(t[0], cp, c, f, r, k)
	var b := _to_screen(t[1], cp, c, f, r, k)
	var d := _to_screen(t[2], cp, c, f, r, k)
	if absf((b - a).cross(d - a)) < 0.01:
		return   # triangulo achatado: o Godot recusaria desenha-lo
	draw_colored_polygon(PackedVector2Array([a, b, d]), col)
