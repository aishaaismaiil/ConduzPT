extends Control
## Mini-mapa: mostra as ruas perto do carro, com o carro sempre a apontar
## para cima. A faixa amarela e o percurso, o circulo amarelo e o destino.

var guide: Node
var radius_m: float = 220.0
var road_info: Array = []   # por rua: Vector3(centro x, centro z, raio)


func _cache_roads() -> void:
	road_info.clear()
	for road in guide.roads:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in road["points"]:
			lo = Vector2(minf(lo.x, float(p[0])), minf(lo.y, float(p[1])))
			hi = Vector2(maxf(hi.x, float(p[0])), maxf(hi.y, float(p[1])))
		var c := (lo + hi) / 2.0
		road_info.append(Vector3(c.x, c.y, (hi - lo).length() / 2.0))


func _draw() -> void:
	if guide == null or guide.car == null:
		return
	var s := size
	var c := s / 2.0
	var k := minf(s.x, s.y) / 2.0 / radius_m
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.05, 0.06, 0.08, 0.7))

	var yaw: float = guide.car.rotation.y
	var f := Vector2(-sin(yaw), -cos(yaw))   # frente do carro no plano (x, z)
	var r := Vector2(-f.y, f.x)              # direita do carro
	var cp := Vector2(guide.car.position.x, guide.car.position.z)

	if road_info.size() != guide.roads.size():
		_cache_roads()
	for ri in range(guide.roads.size()):
		var info: Vector3 = road_info[ri]
		if Vector2(info.x, info.y).distance_to(cp) > radius_m * 1.5 + info.z:
			continue   # rua longe: nao se ve no mini-mapa
		var road: Dictionary = guide.roads[ri]
		var pts := PackedVector2Array()
		for p in road["points"]:
			var o := Vector2(p[0], p[1]) - cp
			pts.append(c + Vector2(o.dot(r), -o.dot(f)) * k)
		if pts.size() >= 2:
			draw_polyline(pts, Color(0.55, 0.58, 0.62), 2.0)

	var route := PackedVector2Array()
	for p in guide.route_pts:
		var o: Vector2 = p - cp
		route.append(c + Vector2(o.dot(r), -o.dot(f)) * k)
	if route.size() >= 2:
		draw_polyline(route, Color(1.0, 0.85, 0.1), 4.0)

	var od: Vector2 = guide.dest_pos - cp
	draw_circle(c + Vector2(od.dot(r), -od.dot(f)) * k, 6.0, Color(1.0, 0.85, 0.1))

	if guide.traffic != null:
		for tc in guide.traffic.cars:
			var tp: Vector2 = tc["pos"]
			var toff := tp - cp
			draw_circle(c + Vector2(toff.dot(r), -toff.dot(f)) * k, 3.5, Color(0.35, 0.65, 1.0))

	var car_shape := PackedVector2Array([c + Vector2(0, -9), c + Vector2(-6, 7), c + Vector2(6, 7)])
	draw_colored_polygon(car_shape, Color(0.9, 0.15, 0.15))
	draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.5), false, 2.0)
