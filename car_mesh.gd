extends RefCounted
## Modelos 3D feitos por codigo (sem assets): carros, rodas e o eletrico de Lisboa.
## Usa-se assim:  const CarMesh := preload("res://car_mesh.gd")
##                var info: Dictionary = CarMesh.build_car(CarMesh.SEDAN, cor, cor_tejadilho, true)
## Cada modelo e UMA malha com poucas superficies (uma por material): e leve para a placa grafica.

const HATCH := 0
const SEDAN := 1
const VAN := 2
const TAXI := 3

const WHEEL_R := 0.32
const WHEEL_W := 0.22


# ================================================================ geometria basica

## Triangulo virado para fora. O Godot desenha a frente dos triangulos no sentido dos
## ponteiros do relogio: se estiver ao contrario (virado para "inside"), troca a ordem.
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var n := (b - a).cross(c - a)
	var out := (a + b + c) / 3.0 - inside
	if n.dot(out) > 0.0:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3) -> void:
	tri(st, a, b, c, inside)
	tri(st, a, c, d, inside)


static func box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	st.set_smooth_group(-1)
	var h := size / 2.0
	var c := center
	var p: Array[Vector3] = []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				p.append(c + Vector3(h.x * sx, h.y * sy, h.z * sz))
	# indices: x(0/4) y(0/2) z(0/1)
	quad(st, p[0], p[1], p[3], p[2], c)   # x-
	quad(st, p[4], p[5], p[7], p[6], c)   # x+
	quad(st, p[0], p[1], p[5], p[4], c)   # y-
	quad(st, p[2], p[3], p[7], p[6], c)   # y+
	quad(st, p[0], p[2], p[6], p[4], c)   # z-
	quad(st, p[1], p[3], p[7], p[5], c)   # z+


## Cilindro deitado ao longo do eixo X (rodas). caps = tampas nas pontas.
static func cylinder_x(st: SurfaceTool, center: Vector3, r: float, w: float, segs: int, caps: bool) -> void:
	st.set_smooth_group(1)
	var hw := w / 2.0
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var y0 := cos(a0) * r
		var z0 := sin(a0) * r
		var y1 := cos(a1) * r
		var z1 := sin(a1) * r
		quad(st, center + Vector3(-hw, y0, z0), center + Vector3(hw, y0, z0),
			center + Vector3(hw, y1, z1), center + Vector3(-hw, y1, z1), center)
	if caps:
		st.set_smooth_group(-1)
		for sx in [-1.0, 1.0]:
			var cc := center + Vector3(hw * sx, 0.0, 0.0)
			for i in range(segs):
				var a0 := TAU * float(i) / float(segs)
				var a1 := TAU * float(i + 1) / float(segs)
				tri(st, cc, cc + Vector3(0.0, cos(a0) * r, sin(a0) * r), cc + Vector3(0.0, cos(a1) * r, sin(a1) * r), center)


## Superficie "esticada" entre secoes. sections = [[z, PackedVector2Array(x, y)], ...].
## ring = a secao e fechada (volta completa). caps = tapa a frente e a traseira.
## sts = uma SurfaceTool por "bocado" da secao (para pintar o tejadilho de outra cor, etc.):
## pick(i_secao, k_bocado) -> indice em sts.
static func loft(sts: Array, pick: Callable, sections: Array, ring: bool, caps: bool) -> void:
	for st in sts:
		(st as SurfaceTool).set_smooth_group(0)
	for i in range(sections.size() - 1):
		var z0: float = sections[i][0]
		var z1: float = sections[i + 1][0]
		var r0: PackedVector2Array = sections[i][1]
		var r1: PackedVector2Array = sections[i + 1][1]
		var n := r0.size()
		var c0 := _center(r0)
		var c1 := _center(r1)
		var inside := Vector3((c0.x + c1.x) / 2.0, (c0.y + c1.y) / 2.0, (z0 + z1) / 2.0)
		var m := n if ring else n - 1
		for k in range(m):
			var k2 := (k + 1) % n
			var st: SurfaceTool = sts[int(pick.call(i, k))]
			quad(st, Vector3(r0[k].x, r0[k].y, z0), Vector3(r1[k].x, r1[k].y, z1),
				Vector3(r1[k2].x, r1[k2].y, z1), Vector3(r0[k2].x, r0[k2].y, z0), inside)
	if caps:
		for e in [0, sections.size() - 1]:
			var z: float = sections[e][0]
			var r: PackedVector2Array = sections[e][1]
			var c := _center(r)
			var dz := 0.3 if e == 0 else -0.3
			var inside := Vector3(c.x, c.y, z + dz)
			var st: SurfaceTool = sts[int(pick.call(-1, 0))]
			st.set_smooth_group(-1)
			for k in range(r.size()):
				var k2 := (k + 1) % r.size()
				tri(st, Vector3(c.x, c.y, z), Vector3(r[k].x, r[k].y, z), Vector3(r[k2].x, r[k2].y, z), inside)
			st.set_smooth_group(0)


static func _center(r: PackedVector2Array) -> Vector2:
	var s := Vector2.ZERO
	for v in r:
		s += v
	return s / float(maxi(r.size(), 1))


# ================================================================ materiais

static func mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.metallic_specular = 0.6
	style_material(m)
	return m


# ================================================================ estilo grafico (Realista / Anime)

## true se no menu se escolheu o estilo "Anime" (cel-shading).
static func toon_on() -> bool:
	return Engine.has_meta("estilo_anime") and bool(Engine.get_meta("estilo_anime"))


## Prepara um material: (1) acaba com as "transparencias" falsas dos modelos descarregados
## (texturas com canal alfa faziam carros e pessoas meio transparentes); (2) no estilo Anime,
## luz em degraus (cel-shading) e um brilho na silhueta, como nos desenhos animados.
static func style_material(mt: Material) -> void:
	var m := mt as StandardMaterial3D
	if m == null:
		return
	var nm := m.resource_name.to_lower()
	var is_glass := nm.contains("glass") or nm.contains("vidro") or nm.contains("window") or nm.contains("windshield") or m.albedo_color.a < 0.9
	if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and not is_glass:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
	if toon_on():
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_TOON
		m.rim_enabled = true
		m.rim = 0.3
		m.rim_tint = 0.6


static func style_mesh(mesh: Mesh) -> void:
	if mesh == null:
		return
	for si in range(mesh.get_surface_count()):
		style_material(mesh.surface_get_material(si))


## Aplica o estilo a tudo dentro de um no (personagens do Mixamo, por exemplo).
static func style_node(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var m := mi.get_active_material(si)
				if m is StandardMaterial3D:
					var m2 := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
					style_material(m2)
					mi.set_surface_override_material(si, m2)
	for c in n.get_children():
		style_node(c)


static func glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := mat(c, 0.0, 0.4)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


# ================================================================ carro

## Medidas de cada tipo: comprimento, linhas da carrocaria e dos vidros.
static func _shape(kind: int) -> Dictionary:
	if kind == HATCH:
		return {
			"len": 3.95, "wheel_z": 1.27,
			"lower": [[-1.97, 0.78, 0.32, 0.60], [-1.88, 0.85, 0.26, 0.75], [-1.45, 0.87, 0.24, 0.84],
				[-0.60, 0.88, 0.24, 0.92], [1.55, 0.88, 0.24, 0.95], [1.88, 0.86, 0.27, 0.92], [1.97, 0.80, 0.34, 0.84]],
			"green": [[-0.60, 0.83, 0.92, 0.83, 0.92], [-0.02, 0.81, 0.93, 0.67, 1.42], [1.30, 0.82, 0.95, 0.69, 1.43],
				[1.80, 0.83, 0.95, 0.74, 1.30], [1.86, 0.84, 0.94, 0.84, 0.94]],
		}
	if kind == VAN:
		return {
			"len": 4.7, "wheel_z": 1.55,
			"lower": [[-2.35, 0.84, 0.36, 0.70], [-2.25, 0.92, 0.30, 0.90], [-1.80, 0.95, 0.28, 1.02],
				[-1.20, 0.96, 0.28, 1.08], [2.20, 0.96, 0.28, 1.08], [2.35, 0.94, 0.32, 1.05]],
			"green": [[-1.20, 0.92, 1.08, 0.92, 1.08], [-0.75, 0.92, 1.08, 0.86, 1.92], [2.30, 0.93, 1.08, 0.88, 1.98],
				[2.34, 0.94, 1.06, 0.94, 1.06]],
		}
	return {
		"len": 4.45, "wheel_z": 1.40,
		"lower": [[-2.22, 0.78, 0.32, 0.60], [-2.12, 0.86, 0.26, 0.75], [-1.65, 0.88, 0.24, 0.83],
			[-0.70, 0.89, 0.24, 0.90], [1.35, 0.89, 0.24, 0.93], [1.95, 0.88, 0.26, 0.93], [2.18, 0.84, 0.30, 0.88],
			[2.23, 0.78, 0.36, 0.80]],
		"green": [[-0.70, 0.84, 0.90, 0.84, 0.90], [-0.08, 0.82, 0.91, 0.68, 1.42], [0.95, 0.83, 0.93, 0.70, 1.43],
			[1.60, 0.85, 0.93, 0.80, 0.97]],
	}


## Devolve {"mesh": ArrayMesh, "mats": {nome: material}, "len": m, "wheel_z": m, "front": z, "rear": z}.
## with_wheels = rodas incluidas (para o transito); o carro da jogadora tem rodas a parte.
static func build_car(kind: int, paint: Color, roof: Color, with_wheels: bool) -> Dictionary:
	var shp := _shape(kind)
	var names := ["paint", "roof", "glass", "dark", "chrome", "head", "tail", "blink_l", "blink_r", "plate"]
	var mats := {
		"paint": mat(paint, 0.55, 0.28),
		"roof": mat(roof, 0.55, 0.28),
		"glass": mat(Color(0.06, 0.08, 0.10), 0.6, 0.05),
		"dark": mat(Color(0.05, 0.05, 0.055), 0.0, 0.75),
		"chrome": mat(Color(0.75, 0.76, 0.78), 0.9, 0.18),
		"head": glow(Color(1.0, 0.97, 0.85), 1.5),
		"tail": glow(Color(0.85, 0.04, 0.04), 0.6),
		"blink_l": glow(Color(1.0, 0.55, 0.0), 0.0),
		"blink_r": glow(Color(1.0, 0.55, 0.0), 0.0),
		"plate": mat(Color(0.95, 0.95, 0.93), 0.0, 0.5),
	}
	var sts := {}
	for nm in names:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts[nm] = st

	# Carrocaria (parte de baixo): secoes com cantos chanfrados
	var sections: Array = []
	for row in shp["lower"]:
		var z: float = row[0]
		var hw: float = row[1]
		var y0: float = row[2]
		var y1: float = row[3]
		var ring := PackedVector2Array([
			Vector2(-hw, y0 + 0.1), Vector2(-hw, y1 - 0.1), Vector2(-hw + 0.12, y1), Vector2(hw - 0.12, y1),
			Vector2(hw, y1 - 0.1), Vector2(hw, y0 + 0.1), Vector2(hw - 0.1, y0), Vector2(-hw + 0.1, y0)])
		sections.append([z, ring])
	loft([sts["paint"]], func(_i: int, _k: int) -> int: return 0, sections, true, true)

	# Habitaculo: vidros dos lados e a frente/tras; tejadilho pintado
	var gsec: Array = []
	for row in shp["green"]:
		gsec.append([float(row[0]), PackedVector2Array([Vector2(-float(row[1]), float(row[2])),
			Vector2(-float(row[3]), float(row[4])), Vector2(float(row[3]), float(row[4])), Vector2(float(row[1]), float(row[2]))])])
	var last := gsec.size() - 2
	loft([sts["glass"], sts["roof"]], func(i: int, k: int) -> int: return 1 if (k == 1 and i > 0 and i < last) else 0,
		gsec, false, false)
	# Pilares do meio (portas)
	var g1: Array = shp["green"][1]
	var g2: Array = shp["green"][2]
	var mid_z: float = (float(g1[0]) + float(g2[0])) / 2.0 + 0.1
	for sx in [-1.0, 1.0]:
		box(sts["roof"], Vector3(0.80 * sx, 1.17, mid_z), Vector3(0.06, 0.48, 0.09))

	var front: float = shp["lower"][0][0]
	var rear: float = shp["lower"][shp["lower"].size() - 1][0]
	var wz: float = shp["wheel_z"]
	# Para-choques, grelha, embaladeiras, espelhos
	box(sts["dark"], Vector3(0.0, 0.36, front - 0.01), Vector3(1.62, 0.16, 0.12))
	box(sts["dark"], Vector3(0.0, 0.40, rear + 0.01), Vector3(1.62, 0.16, 0.12))
	box(sts["dark"], Vector3(0.0, 0.58, front - 0.04), Vector3(0.8, 0.13, 0.05))
	for sx in [-1.0, 1.0]:
		box(sts["dark"], Vector3(0.87 * sx, 0.27, 0.0), Vector3(0.05, 0.1, absf(rear - front) - 2.0 * WHEEL_R - 0.6))
		var mz: float = float(g1[0]) + 0.12
		box(sts["paint"], Vector3(0.96 * sx, float(g1[2]) + 0.12, mz), Vector3(0.16, 0.11, 0.09))
		# farois, farolins, piscas
		box(sts["head"], Vector3(0.58 * sx, 0.70, front + 0.03), Vector3(0.34, 0.12, 0.06))
		box(sts["tail"], Vector3(0.62 * sx, 0.80, rear - 0.02), Vector3(0.32, 0.13, 0.06))
		var bl: String = "blink_l" if sx < 0.0 else "blink_r"
		box(sts[bl], Vector3(0.83 * sx, 0.69, front + 0.05), Vector3(0.1, 0.08, 0.06))
		box(sts[bl], Vector3(0.82 * sx, 0.68, rear - 0.03), Vector3(0.1, 0.08, 0.06))
	# Matriculas (brancas com a faixa azul europeia)
	for z in [front - 0.08, rear + 0.08]:
		box(sts["plate"], Vector3(0.0, 0.52, z), Vector3(0.52, 0.11, 0.02))
		box(sts["dark"], Vector3(-0.235, 0.52, z), Vector3(0.05, 0.11, 0.025))
	# Puxadores das portas (cromados)
	for sx in [-1.0, 1.0]:
		for dz in [-0.35, 0.65]:
			box(sts["chrome"], Vector3(0.895 * sx, 0.84, mid_z + dz), Vector3(0.02, 0.03, 0.14))
	# Sinal de taxi
	if kind == TAXI:
		box(sts["head"], Vector3(0.0, 1.5, 0.45), Vector3(0.45, 0.13, 0.18))

	if with_wheels:
		for sx in [-1.0, 1.0]:
			for z in [-wz, wz]:
				var c := Vector3(0.80 * sx, WHEEL_R, z)
				cylinder_x(sts["dark"], c, WHEEL_R, WHEEL_W, 12, true)
				cylinder_x(sts["chrome"], c + Vector3(0.012 * sx, 0.0, 0.0), WHEEL_R * 0.62, WHEEL_W, 10, true)

	var mesh := ArrayMesh.new()
	for nm in names:
		var st: SurfaceTool = sts[nm]
		st.generate_normals()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[nm])
	return {"mesh": mesh, "mats": mats, "len": shp["len"], "wheel_z": wz, "front": front, "rear": rear}


## Roda com pneu e jante (para o carro da jogadora, que roda e vira).
static func build_wheel() -> ArrayMesh:
	var tire := SurfaceTool.new()
	tire.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	cylinder_x(tire, Vector3.ZERO, WHEEL_R, WHEEL_W, 16, true)
	cylinder_x(rim, Vector3(0.012, 0.0, 0.0), WHEEL_R * 0.62, WHEEL_W, 12, true)
	# raios da jante (para se ver a roda a girar)
	for i in range(5):
		var a := TAU * float(i) / 5.0
		var p := Vector3(0.125, cos(a) * 0.1, sin(a) * 0.1)
		box(rim, p, Vector3(0.02, 0.05 + absf(sin(a)) * 0.12, 0.05 + absf(cos(a)) * 0.12))
	var mesh := ArrayMesh.new()
	tire.generate_normals()
	tire.commit(mesh)
	mesh.surface_set_material(0, mat(Color(0.05, 0.05, 0.055), 0.0, 0.85))
	rim.generate_normals()
	rim.commit(mesh)
	mesh.surface_set_material(1, mat(Color(0.7, 0.71, 0.73), 0.85, 0.22))
	return mesh


# ================================================================ eletrico

## Eletrico "Remodelado" de Lisboa: amarelo em baixo, creme em cima, 8,4 m.
static func build_tram() -> ArrayMesh:
	var names := ["yellow", "cream", "glass", "dark", "grey", "head"]
	var mats := {
		"yellow": mat(Color(0.95, 0.72, 0.05), 0.2, 0.35),
		"cream": mat(Color(0.93, 0.90, 0.80), 0.1, 0.45),
		"glass": mat(Color(0.07, 0.09, 0.11), 0.6, 0.05),
		"dark": mat(Color(0.08, 0.08, 0.08), 0.2, 0.7),
		"grey": mat(Color(0.45, 0.46, 0.48), 0.5, 0.5),
		"head": glow(Color(1.0, 0.95, 0.8), 1.5),
	}
	var sts := {}
	for nm in names:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts[nm] = st
	var L := 8.4
	var hl := L / 2.0
	box(sts["dark"], Vector3(0.0, 0.42, 0.0), Vector3(2.0, 0.5, L - 1.6))        # chassis / rodas
	box(sts["yellow"], Vector3(0.0, 1.15, 0.0), Vector3(2.3, 1.0, L))            # caixa amarela
	box(sts["glass"], Vector3(0.0, 2.05, 0.0), Vector3(2.26, 0.8, L - 0.1))      # janelas
	var z := -hl + 0.45
	while z < hl - 0.3:                                                          # pilares das janelas
		box(sts["cream"], Vector3(0.0, 2.05, z), Vector3(2.32, 0.82, 0.12))
		z += 0.95
	box(sts["cream"], Vector3(0.0, 2.6, 0.0), Vector3(2.32, 0.3, L))             # faixa creme
	box(sts["grey"], Vector3(0.0, 2.85, 0.0), Vector3(2.1, 0.22, L - 0.3))       # tejadilho
	box(sts["dark"], Vector3(0.0, 2.95, 0.0), Vector3(0.5, 0.12, 1.4))           # base do troley
	box(sts["dark"], Vector3(0.0, 3.6, 0.6), Vector3(0.05, 1.2, 0.05))           # vara do troley (simplificada)
	for sz in [-1.0, 1.0]:
		box(sts["head"], Vector3(0.0, 1.35, hl * sz + 0.02 * sz), Vector3(0.3, 0.2, 0.06))
		box(sts["dark"], Vector3(0.0, 0.75, hl * sz + 0.04 * sz), Vector3(2.0, 0.15, 0.1))
	var mesh := ArrayMesh.new()
	for nm in names:
		var st: SurfaceTool = sts[nm]
		st.generate_normals()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[nm])
	return mesh


# ================================================================ modelos descarregados

## Junta todas as pecas de um modelo (.glb/.fbx) numa so malha, ja ajustada ao tamanho real:
## - by_height = true: a altura fica "size"; false: o comprimento (eixo maior) fica "size",
##   virado ao longo do eixo Z;
## - centrada, assente no chao (y = 0);
## - pecas com o mesmo material juntas (muito menos trabalho para a placa grafica).
static func flatten_scene(scene: PackedScene, size: float, by_height: bool, flip: bool = false, max_tris: int = 0, max_ratio: float = 0.0) -> ArrayMesh:
	var root := scene.instantiate()
	var parts: Array = []
	_collect_meshes(root, Transform3D.IDENTITY, parts)
	root.free()
	if parts.is_empty():
		return null
	# Modelos pesados demais sao recusados ANTES do trabalho todo (poupa muito tempo ao carregar)
	if max_tris > 0:
		var tris := 0
		for p in parts:
			var pm2: Mesh = p[0]
			var am2 := pm2 as ArrayMesh
			if am2 == null:
				continue
			for si in range(am2.get_surface_count()):
				var n_idx := am2.surface_get_array_index_len(si)
				tris += int(float(n_idx if n_idx > 0 else am2.surface_get_array_len(si)) / 3.0)
		if tris > max_tris:
			print("Modelo com ", tris, " triangulos (maximo ", max_tris, "): ignorado.")
			return null
	var box := AABB()
	var first := true
	for p in parts:
		var pm: Mesh = p[0]
		var pt: Transform3D = p[1]
		var b := pt * pm.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	# Ficheiros com varios carros lado a lado (largura quase igual ao comprimento):
	# recusados ja aqui, antes do trabalho pesado de juntar as pecas.
	if max_ratio > 0.0:
		var lo := minf(box.size.x, box.size.z)
		var hi := maxf(box.size.x, box.size.z)
		# um carro tem ~0,40 de largura por comprimento; varios lado a lado ficam "quadrados",
		# varios em fila ficam compridos e finos demais
		if hi > 0.0 and (lo > hi * max_ratio or lo < hi * 0.28):
			print("Modelo com proporcoes de varios objetos juntos: ignorado.")
			return null
	var rot := 0.0
	if not by_height and box.size.x > box.size.z:
		rot = PI / 2.0
	var dim := box.size.y if by_height else maxf(box.size.x, box.size.z)
	var k := size / maxf(dim, 0.0001)
	var c := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var r := Basis(Vector3.UP, rot)
	var base := Transform3D(r * Basis.from_scale(Vector3(k, k, k)), r * (-(c * k)))
	# Veiculos: no jogo a frente e -Z. Descobre onde esta a frente (o capo e mais baixo do que
	# a traseira) e, se estiver ao contrario, vira 180 graus. Sem diferenca clara, segue a regra
	# dos ficheiros .glb (frente para +Z), que e o que a maioria dos modelos do Sketchfab usa.
	if not by_height:
		var turn := _front_is_plus_z(parts, base)
		if turn == 0 and rot == 0.0:
			turn = 1
		if turn == 1:
			rot += PI
		print("   frente do modelo: ", "rodado 180 graus" if turn == 1 else "ja estava certo", (" (+ inverter)" if flip else ""))
	# "inverter" no nome do ficheiro: roda mais 180 graus (para quando a deteccao falha)
	if flip:
		rot += PI
	r = Basis(Vector3.UP, rot)
	base = Transform3D(r * Basis.from_scale(Vector3(k, k, k)), r * (-(c * k)))
	var groups: Dictionary = {}   # "material_formato" -> [SurfaceTool, material]
	for p in parts:
		var mesh: Mesh = p[0]
		var xf: Transform3D = base * (p[1] as Transform3D)
		var over: Material = p[2]
		for si in range(mesh.get_surface_count()):
			var mat: Material = over if over != null else mesh.surface_get_material(si)
			var am := mesh as ArrayMesh
			var fmt: int = am.surface_get_format(si) if am != null else 0
			var key := str(mat.get_instance_id() if mat != null else 0) + "_" + str(fmt)
			if not groups.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[key] = [st, mat]
			var g: Array = groups[key]
			(g[0] as SurfaceTool).append_from(mesh, si, xf)
	var out := ArrayMesh.new()
	for key in groups.keys():
		var g2: Array = groups[key]
		var st2: SurfaceTool = g2[0]
		var before := out.get_surface_count()
		var arrays := st2.commit_to_arrays()
		_fix_normals(arrays)
		# so posicoes, normais, tangentes, cores e UVs: os ossos e os canais "custom" de alguns
		# modelos (Sketchfab) vem num formato que o Godot recusa aqui, e nao precisamos deles
		for ai in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			arrays[ai] = null
		var verts = arrays[Mesh.ARRAY_VERTEX]
		if verts is PackedVector3Array and (verts as PackedVector3Array).size() > 0:
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if out.get_surface_count() == before:
			st2.commit(out)   # plano B: como antes (sem corrigir as normais)
		if out.get_surface_count() > before and g2[1] != null:
			out.surface_set_material(out.get_surface_count() - 1, g2[1])
	style_mesh(out)
	return out


## 1 = a frente do veiculo esta para +Z (tem de rodar), -1 = ja esta para -Z, 0 = nao se sabe.
## Compara a altura maxima nas duas pontas (15% de cada lado): a frente (capo) e mais baixa.
static func _front_is_plus_z(parts: Array, base: Transform3D) -> int:
	var pts: Array[Vector3] = []
	var total := 0
	for p in parts:
		var m: Mesh = p[0]
		for si in range(m.get_surface_count()):
			total += (m.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var stride := maxi(1, int(float(total) / 30000.0))
	var zmin := INF
	var zmax := -INF
	for p in parts:
		var m: Mesh = p[0]
		var xf: Transform3D = base * (p[1] as Transform3D)
		for si in range(m.get_surface_count()):
			var vs: PackedVector3Array = m.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			var i := 0
			while i < vs.size():
				var w := xf * vs[i]
				pts.append(w)
				zmin = minf(zmin, w.z)
				zmax = maxf(zmax, w.z)
				i += stride
	if pts.size() < 50:
		return 0
	var span := zmax - zmin
	var top_minus := 0.0
	var top_plus := 0.0
	for w in pts:
		if w.z < zmin + span * 0.15:
			top_minus = maxf(top_minus, w.y)
		elif w.z > zmax - span * 0.15:
			top_plus = maxf(top_plus, w.y)
	if top_plus < top_minus * 0.9:
		return 1
	if top_minus < top_plus * 0.9:
		return -1
	return 0


## Ao mudar o tamanho do modelo, as normais e tangentes (que dizem como a luz bate na
## superficie) ficam com o comprimento errado e o modelo fica com manchas escuras ou
## brilhos estranhos. Aqui voltam a ter comprimento 1.
static func _fix_normals(arrays: Array) -> void:
	var vv = arrays[Mesh.ARRAY_VERTEX]
	if vv is PackedVector3Array and (vv as PackedVector3Array).size() > 300000:
		return   # modelo enorme: corrigir ponto a ponto demoraria demasiado
	var nrm = arrays[Mesh.ARRAY_NORMAL]
	if nrm is PackedVector3Array:
		var n3: PackedVector3Array = nrm
		for i in range(n3.size()):
			var v := n3[i]
			if v.length_squared() > 0.0:
				n3[i] = v.normalized()
		arrays[Mesh.ARRAY_NORMAL] = n3
	var tan = arrays[Mesh.ARRAY_TANGENT]
	if tan is PackedFloat32Array:
		var t4: PackedFloat32Array = tan
		var i := 0
		while i + 3 < t4.size():
			var tv := Vector3(t4[i], t4[i + 1], t4[i + 2])
			if tv.length_squared() > 0.0:
				tv = tv.normalized()
				t4[i] = tv.x
				t4[i + 1] = tv.y
				t4[i + 2] = tv.z
			i += 4
		arrays[Mesh.ARRAY_TANGENT] = t4


## Como flatten_scene, mas lembra-se dos modelos RECUSADOS (pesados demais ou com varios
## carros no mesmo ficheiro) num ficheiro pequeno em user://modelos_cache/, para da proxima
## vez nem se perder tempo a abri-los. (Os modelos aceites nao se guardam: ocupariam muito disco.)
static func flatten_cached(path: String, size: float, by_height: bool, flip: bool = false, max_tris: int = 0, max_ratio: float = 0.0) -> ArrayMesh:
	DirAccess.make_dir_recursive_absolute("user://modelos_cache")
	var stamp := str(FileAccess.get_modified_time(path))
	var tag := path.get_file().get_basename().validate_filename() + "_" + str(snappedf(size, 0.1)) + "_" + stamp + "_v3"
	var no_path := "user://modelos_cache/" + tag + ".nao"
	if FileAccess.file_exists(no_path):
		return null
	var res = load(path)
	if not (res is PackedScene):
		return null
	var mesh := flatten_scene(res, size, by_height, flip, max_tris, max_ratio)
	if mesh == null:
		var f := FileAccess.open(no_path, FileAccess.WRITE)
		if f != null:
			f.store_string("recusado")
	return mesh


static func _collect_meshes(n: Node, parent_xf: Transform3D, out: Array) -> void:
	var xf := parent_xf
	if n is Node3D:
		xf = parent_xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.visible:
			out.append([mi.mesh, xf, mi.material_override])
	for c in n.get_children():
		_collect_meshes(c, xf, out)
