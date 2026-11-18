extends Node3D
## Semaforos e sinais de STOP / cedencia de passagem, nos sitios reais (OpenStreetMap).
## - Os semaforos alternam entre as duas "direcoes" de cada cruzamento
##   (verde 14 s, amarelo 3 s, vermelho para todos 2 s).
## - Os carros do transito param no vermelho e no STOP.
## - Tu levas MULTA se passares no vermelho ou nao parares no STOP
##   (valores minimos do Codigo da Estrada para infracoes graves).
## Se o mapa nao tiver semaforos, poe semaforos nos cruzamentos maiores.

const GREEN: float = 14.0
const YELLOW: float = 3.0
const ALL_RED: float = 2.0
const CYCLE: float = 2.0 * (GREEN + YELLOW + ALL_RED)
const VIEW_RANGE: float = 160.0

var guide: Node
var time: float = 0.0
var clusters: Array = []     # {pos, offset, axis, mats: [[r, y, g], [r, y, g]]}
var heads: Array = []        # um por cada aproximacao controlada (ver _add_head)
var by_edge: Dictionary = {} # Vector2i(de, para) -> indice em heads
var stop_lines := SurfaceTool.new()
var n_stop_lines: int = 0


func setup(g: Node, signals: Array, stops: Array) -> void:
	guide = g
	stop_lines.begin(Mesh.PRIMITIVE_TRIANGLES)
	var signal_nodes: Array = []
	for s in signals:
		var p := Vector2(float(s[0]), float(s[1]))
		var id: int = guide._closest_id(p)
		if guide.id_to_pos[id].distance_to(p) < 12.0 and not signal_nodes.has(id):
			signal_nodes.append(id)
	if signal_nodes.is_empty():
		signal_nodes = _guess_signal_nodes()
	for id in signal_nodes:
		_add_signal(int(id))
	var n_stop := 0
	for st in stops:
		var p := Vector2(float(st["pos"][0]), float(st["pos"][1]))
		var id: int = guide._closest_id(p)
		if guide.id_to_pos[id].distance_to(p) < 12.0:
			n_stop += _add_stop(id, str(st["kind"]))
	_commit_stop_lines()
	print("Semaforos: ", clusters.size(), " cruzamentos, ", heads.size(), " sinais (", n_stop, " STOP/cedencia)")


# ================================================================ construcao

## Sem dados: cruzamentos com 4 ou mais ruas ganham semaforos.
func _guess_signal_nodes() -> Array:
	var res: Array = []
	for id in guide.adj.keys():
		if guide.adj[id].size() >= 4:
			res.append(int(id))
	return res


func _cluster_for(p: Vector2) -> int:
	for i in range(clusters.size()):
		var c: Dictionary = clusters[i]
		var cp: Vector2 = c["pos"]
		if cp.distance_to(p) < 35.0:
			return i
	var mats: Array = []
	for ph in range(2):
		var trio: Array = []
		var cols: Array[Color] = [Color(1.0, 0.1, 0.05), Color(1.0, 0.7, 0.0), Color(0.1, 1.0, 0.3)]
		for col in cols:
			var m := StandardMaterial3D.new()
			m.albedo_color = col.darkened(0.7)
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = 0.0
			trio.append(m)
		mats.append(trio)
	clusters.append({"pos": p, "offset": randf() * CYCLE, "axis": Vector2.ZERO, "mats": mats})
	return clusters.size() - 1


## Aproximacoes que entram no no "id" vindas de mais longe do centro do cruzamento.
func _approaches(id: int, center: Vector2) -> Array:
	var res: Array = []
	var np: Vector2 = guide.id_to_pos[id]
	for m in guide.adj[id].keys():
		var from := int(m)
		if not guide.out[from].has(id):
			continue
		var fp: Vector2 = guide.id_to_pos[from]
		if fp.distance_to(center) + 0.5 < np.distance_to(center) or fp.distance_to(np) < 2.0:
			continue
		res.append(from)
	return res


## Centro do cruzamento mais perto (no com 3 ou mais ruas, ate 30 m).
func _junction_near(id: int) -> Vector2:
	var np: Vector2 = guide.id_to_pos[id]
	if guide.adj[id].size() >= 3:
		return np
	var best := np + Vector2(0.001, 0.0)
	var best_d := 30.0
	var frontier: Array = [id]
	var seen := {id: true}
	for _depth in range(4):
		var nxt: Array = []
		for f in frontier:
			for m in guide.adj[int(f)].keys():
				if seen.has(m):
					continue
				seen[m] = true
				nxt.append(m)
				var mp: Vector2 = guide.id_to_pos[int(m)]
				var d := mp.distance_to(np)
				if guide.adj[int(m)].size() >= 3 and d < best_d:
					best_d = d
					best = mp
		frontier = nxt
	return best


func _add_signal(id: int) -> void:
	var np: Vector2 = guide.id_to_pos[id]
	var center := _junction_near(id)
	var ci := _cluster_for(center)
	var cl: Dictionary = clusters[ci]
	var is_center: bool = guide.adj[id].size() >= 3
	for from in _approaches(id, center):
		if by_edge.has(Vector2i(int(from), id)):
			continue
		var fp: Vector2 = guide.id_to_pos[int(from)]
		var dir := (np - fp).normalized()
		var axis: Vector2 = cl["axis"]
		if axis == Vector2.ZERO:
			axis = dir
			cl["axis"] = dir
		var phase := 0 if absf(dir.dot(axis)) > 0.707 else 1
		var back := 7.0 if is_center else 1.5
		back = minf(back, fp.distance_to(np) - 1.0)
		_add_head(int(from), id, "light", ci, phase, np - dir * back, dir)


func _add_stop(id: int, kind: String) -> int:
	var np: Vector2 = guide.id_to_pos[id]
	var count := 0
	var center := _junction_near(id)
	for from in _approaches(id, center):
		if by_edge.has(Vector2i(int(from), id)):
			continue
		var fp: Vector2 = guide.id_to_pos[int(from)]
		var dir := (np - fp).normalized()
		var back := 6.0 if center.distance_to(np) < 0.01 else 1.0
		back = minf(back, fp.distance_to(np) - 1.0)
		_add_head(int(from), id, kind, -1, 0, np - dir * back, dir)
		count += 1
	return count


func _add_head(from: int, to: int, kind: String, ci: int, phase: int, stop: Vector2, dir: Vector2) -> void:
	var half: float = float(guide.edge_width.get(Vector2i(from, to), 6.0)) / 2.0
	var oneway: bool = not guide.out[to].has(from)
	var right := Vector2(-dir.y, dir.x)
	var h := {
		"from": from, "to": to, "kind": kind, "cluster": ci, "phase": phase,
		"stop": stop, "dir": dir, "half": half, "prev": -999.0, "min_speed": 99.0,
	}
	by_edge[Vector2i(from, to)] = heads.size()
	heads.append(h)

	# Linha de paragem (so na metade direita, a nao ser em sentido unico)
	var l0 := -half + 0.3 if oneway else 0.2
	var a := stop + right * l0
	var b := stop + right * (half - 0.3)
	var y: float = guide.road_height + 0.055
	var t := dir * 0.25
	for q in [a - t, b - t, b + t, a - t, b + t, a + t]:
		var q2: Vector2 = q
		stop_lines.add_vertex(Vector3(q2.x, y + _gh(q2), q2.y))
	n_stop_lines += 1

	# O poste fica do lado direito, virado para quem chega.
	var pp := stop + right * (half + 0.7)
	var root := Node3D.new()
	root.position = Vector3(pp.x, guide.road_height + _gh(pp), pp.y)
	root.rotation.y = atan2(-dir.x, -dir.y)   # a frente (-Z) aponta para quem chega
	root.rotation.y += PI
	add_child(root)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.1, 0.1, 0.11)
	if kind == "light":
		_mesh(root, _cyl(0.07, 3.2), Vector3(0.0, 1.6, 0.0), dark)
		_mesh(root, _box(Vector3(0.38, 1.05, 0.3)), Vector3(0.0, 3.55, 0.0), dark)
		var all_mats: Array = clusters[ci]["mats"]
		var mats: Array = all_mats[phase]
		for k in range(3):
			var lamp := _mesh(root, _sphere(0.13), Vector3(0.0, 3.88 - k * 0.32, -0.14), mats[k])
			lamp.visibility_range_end = VIEW_RANGE
	else:
		var grey := StandardMaterial3D.new()
		grey.albedo_color = Color(0.45, 0.46, 0.48)
		_mesh(root, _cyl(0.045, 2.4), Vector3(0.0, 1.2, 0.0), grey)
		var red := StandardMaterial3D.new()
		red.albedo_color = Color(0.8, 0.05, 0.05)
		var plate := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.42 if kind == "stop" else 0.55
		cm.bottom_radius = cm.top_radius
		cm.height = 0.03
		cm.radial_segments = 8 if kind == "stop" else 3
		cm.rings = 1
		plate.mesh = cm
		plate.material_override = red
		# o disco (eixo Y) passa a olhar para a frente (-Z); o triangulo fica de bico para baixo
		var spin := (PI / 8.0) if kind == "stop" else 0.0
		plate.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0) * Basis(Vector3.UP, spin), Vector3(0.0, 2.35, 0.0))
		root.add_child(plate)
		var lbl := Label3D.new()
		lbl.text = "STOP" if kind == "stop" else ""
		lbl.font_size = 56
		lbl.pixel_size = 0.005
		lbl.outline_size = 0
		lbl.double_sided = false
		lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lbl.position = Vector3(0.0, 2.35, -0.03)
		lbl.rotation.y = PI
		lbl.visibility_range_end = 80.0
		root.add_child(lbl)
		if kind == "give_way":
			var inner := MeshInstance3D.new()
			var im := CylinderMesh.new()
			im.top_radius = 0.38
			im.bottom_radius = 0.38
			im.height = 0.04
			im.radial_segments = 3
			im.rings = 1
			inner.mesh = im
			var white := StandardMaterial3D.new()
			white.albedo_color = Color(0.97, 0.97, 0.97)
			inner.material_override = white
			inner.transform = plate.transform
			root.add_child(inner)


## Altura do terreno (colinas) num ponto; 0 se o mapa for plano.
func _gh(p: Vector2) -> float:
	var ter = guide.get("terrain")
	if ter != null and bool(ter.get("ok")):
		return float(ter.h2(p))
	return 0.0


func _commit_stop_lines() -> void:
	if n_stop_lines == 0:
		return
	stop_lines.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = stop_lines.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.9, 0.86)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)


func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	mi.visibility_range_end = VIEW_RANGE
	parent.add_child(mi)
	return mi


func _cyl(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 8
	m.rings = 1
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 10
	m.rings = 5
	return m


# ================================================================ estado

## 0 = verde, 1 = amarelo, 2 = vermelho
func state_of(ci: int, phase: int) -> int:
	var cl: Dictionary = clusters[ci]
	var t := fmod(time + float(cl["offset"]), CYCLE)
	if phase == 1:
		t = fmod(t + CYCLE / 2.0, CYCLE)
	if t < GREEN:
		return 0
	if t < GREEN + YELLOW:
		return 1
	return 2


## Para o transito: distancia (ao longo do troco de -> para) a que o carro tem de parar,
## ou -1 se pode seguir. "dist_to_end" = quanto falta ate ao fim do troco.
func stop_distance(from: int, to: int, dist_to_end: float, already_stopped: bool) -> float:
	if not by_edge.has(Vector2i(from, to)):
		return -1.0
	var h: Dictionary = heads[int(by_edge[Vector2i(from, to)])]
	var to_pos: Vector2 = guide.id_to_pos[to]
	var stop_p: Vector2 = h["stop"]
	var stop_d: float = dist_to_end - stop_p.distance_to(to_pos)
	if stop_d < -0.5:
		return -1.0
	var kind: String = h["kind"]
	if kind == "light":
		var st := state_of(int(h["cluster"]), int(h["phase"]))
		if st == 2 or (st == 1 and stop_d > 12.0):
			return stop_d
		return -1.0
	if kind == "stop" and not already_stopped:
		return stop_d
	return -1.0


func _process(delta: float) -> void:
	time += delta
	for ci in range(clusters.size()):
		var mats: Array = clusters[ci]["mats"]
		for ph in range(2):
			var st := state_of(ci, ph)
			var trio: Array = mats[ph]
			(trio[0] as StandardMaterial3D).emission_energy_multiplier = 3.0 if st == 2 else 0.0
			(trio[1] as StandardMaterial3D).emission_energy_multiplier = 3.0 if st == 1 else 0.0
			(trio[2] as StandardMaterial3D).emission_energy_multiplier = 3.0 if st == 0 else 0.0


# ================================================================ multas

func _physics_process(_delta: float) -> void:
	var car: Node3D = guide.car
	if car == null:
		return
	var pp := Vector2(car.position.x, car.position.z)
	var spd := absf(float(car.get("speed")))
	var yaw: float = car.rotation.y
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	for h in heads:
		var stop: Vector2 = h["stop"]
		if stop.distance_squared_to(pp) > 900.0:
			h["prev"] = -999.0
			h["min_speed"] = 99.0
			continue
		var dir: Vector2 = h["dir"]
		var rel := pp - stop
		var along := rel.dot(dir)
		var lat := absf(rel.dot(Vector2(-dir.y, dir.x)))
		if along < 0.0 and along > -15.0:
			h["min_speed"] = minf(float(h["min_speed"]), spd)
		var prev: float = h["prev"]
		if prev < 0.0 and prev > -50.0 and along >= 0.0 and lat < float(h["half"]) + 1.0 and fwd.dot(dir) > 0.5 and spd > 1.0:
			var kind: String = h["kind"]
			if kind == "light" and state_of(int(h["cluster"]), int(h["phase"])) == 2:
				car.call("fine", "Passou o sinal vermelho!", 120, 30)
			elif kind == "stop" and float(h["min_speed"]) > 0.8:
				car.call("fine", "Não parou no STOP!", 120, 20)
			h["min_speed"] = 99.0
		h["prev"] = along
