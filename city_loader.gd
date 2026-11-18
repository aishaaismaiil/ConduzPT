extends Node3D
## Constroi uma cidade simples (ruas + edificios) a partir do JSON
## gerado pelo osm_to_json.py. Funciona no Godot 4.x.
##
## Como usar: poe este script num Node3D (a raiz da cena), copia o
## ficheiro .json para a pasta do projeto e ajusta "json_path" abaixo
## (ou no Inspector). Carrega em Play (F5).
##
## Dados (c) OpenStreetMap contributors (ODbL): mantem a atribuicao.

@export var json_path: String = "res://lisboa.json"
@export var road_height: float = 0.3
@export var show_ground: bool = true
## true = conduzes um carro (W A S D ou setas); false = camara livre
@export var drive_mode: bool = true
## arvores ao longo das ruas
@export var trees: bool = true
## candeeiros, placas com os nomes das ruas e sinais de transito
@export var street_furniture: bool = true
## suavizar os "dentes" das arestas (desliga se o jogo ficar lento)
@export var antialiasing: bool = true

const ASPHALT_SHADER := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float fine = vnoise(wpos.xz * 6.0) * (1.0 - smoothstep(10.0, 40.0, dist));
	float n = vnoise(wpos.xz * 0.35) * 0.6 + fine * 0.4;
	vec3 c = vec3(0.15, 0.15, 0.16) + (n - 0.5) * 0.07;
	float patchy = smoothstep(0.72, 0.76, vnoise(wpos.xz * 0.07 + 13.0));
	c = mix(c, vec3(0.10, 0.10, 0.11), patchy * 0.7);
	ALBEDO = c;
	ROUGHNESS = 0.85;
}
"""

# Calcada portuguesa: pedrinhas brancas com ondas pretas (como no Rossio).
const CALCADA_SHADER := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float close = 1.0 - smoothstep(8.0, 30.0, dist);
	vec2 p = wpos.xz * 9.0;
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float stone = hash(cell);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float mortar = (1.0 - smoothstep(0.05, 0.14, edge)) * close;
	float wave = sin(wpos.x * 0.45 + sin(wpos.z * 0.35) * 2.2);
	float dark = step(0.86, wave);
	vec3 white = vec3(0.84, 0.82, 0.76) * (0.92 + stone * 0.12 * close);
	vec3 black = vec3(0.17, 0.17, 0.18) * (0.9 + stone * 0.2 * close);
	vec3 c = mix(white, black, dark);
	c = mix(c, vec3(0.48, 0.46, 0.42), mortar * 0.6);
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
"""


func _ready() -> void:
	var data := _load_json(json_path)
	if data.is_empty():
		return
	if antialiasing:
		get_viewport().msaa_3d = Viewport.MSAA_2X
	if show_ground:
		_add_ground(data["bounds"])
	_add_roads(data["roads"])
	_add_buildings(data["buildings"])
	if trees:
		_add_trees(data["roads"], data["buildings"])
	if street_furniture:
		_add_lamps(data["roads"], data["buildings"])
		var signs := Node3D.new()
		signs.set_script(load("res://street_signs.gd"))
		add_child(signs)
		signs.call("build", data["roads"], road_height)
	_add_light_and_environment()
	if drive_mode:
		_spawn_car(data["roads"])
	else:
		_add_fly_camera()
	print("Cidade criada: ", data["roads"].size(), " ruas, ", data["buildings"].size(), " edificios.")


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Nao encontrei o ficheiro: " + path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("O JSON nao e valido: " + path)
		return {}
	return parsed


func _make_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	# Desliga o "culling" para nao dependermos da orientacao dos triangulos.
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


func _add_ground(bounds: Dictionary) -> void:
	var margin := 400.0
	var min_x: float = float(bounds["min_x"])
	var max_x: float = float(bounds["max_x"])
	var min_z: float = float(bounds["min_z"])
	var max_z: float = float(bounds["max_z"])
	var plane := PlaneMesh.new()
	plane.size = Vector2(max_x - min_x + margin * 2.0, max_z - min_z + margin * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position = Vector3((max_x + min_x) / 2.0, 0.0, (max_z + min_z) / 2.0)
	mi.material_override = _make_material(Color(0.36, 0.45, 0.32))
	add_child(mi)


func _add_roads(roads: Array) -> void:
	var st := SurfaceTool.new()   # asfalto
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sw := SurfaceTool.new()   # passeios
	sw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mk := SurfaceTool.new()   # marcas brancas: tracejado, linhas laterais, passadeiras
	mk.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Cruzamentos: pontos que aparecem em mais do que uma rua.
	var uses: Dictionary = {}
	for road in roads:
		for p in road["points"]:
			var key := Vector2i(roundi(float(p[0]) * 10.0), roundi(float(p[1]) * 10.0))
			uses[key] = int(uses.get(key, 0)) + 1
	for road in roads:
		var pts: Array = road["points"]
		var width: float = float(road["width"])
		var half: float = width / 2.0
		var dashed: bool = width >= 5.0 and not bool(road.get("oneway", false))
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var dir := b - a
			var seg_len := dir.length()
			if seg_len < 0.01:
				continue
			var u := dir / seg_len
			var nrm := Vector2(-u.y, u.x)
			_add_ribbon(st, a, b, nrm * half, road_height)
			_add_ribbon(sw, a, b, nrm * (half + 2.2), road_height - 0.1)
			# linhas continuas nas bermas
			if width >= 6.0:
				for sd in [-1.0, 1.0]:
					var off: Vector2 = nrm * (half - 0.35) * float(sd)
					_add_ribbon(mk, a + off, b + off, nrm * 0.06, road_height + 0.05)
			# passadeiras perto dos cruzamentos
			if seg_len > 16.0:
				var ka := Vector2i(roundi(a.x * 10.0), roundi(a.y * 10.0))
				var kb := Vector2i(roundi(b.x * 10.0), roundi(b.y * 10.0))
				if int(uses.get(ka, 0)) >= 2:
					_add_zebra(mk, a + u * 5.0, u, nrm, half)
				if int(uses.get(kb, 0)) >= 2:
					_add_zebra(mk, b - u * 8.0, u, nrm, half)
			if dashed:
				var s := 1.0
				while s < seg_len - 1.0:
					var e := minf(s + 3.0, seg_len)
					_add_ribbon(mk, a + u * s, a + u * e, nrm * 0.1, road_height + 0.06)
					s += 7.0
	_commit_mesh(st, Color(0.16, 0.16, 0.17), false, ASPHALT_SHADER)
	_commit_mesh(sw, Color(0.62, 0.60, 0.56), false, CALCADA_SHADER)
	_commit_mesh(mk, Color(0.85, 0.85, 0.80), true)


## Passadeira: riscas brancas de 3 m, paralelas a rua, ao longo da largura.
func _add_zebra(st: SurfaceTool, start: Vector2, u: Vector2, nrm: Vector2, half: float) -> void:
	var o := -half + 0.6
	while o < half - 0.5:
		var p := start + nrm * o
		_add_ribbon(st, p, p + u * 3.0, nrm * 0.25, road_height + 0.05)
		o += 1.0


func _add_ribbon(st: SurfaceTool, a: Vector2, b: Vector2, n: Vector2, y: float) -> void:
	_add_quad(
		st,
		Vector3(a.x + n.x, y, a.y + n.y),
		Vector3(a.x - n.x, y, a.y - n.y),
		Vector3(b.x - n.x, y, b.y - n.y),
		Vector3(b.x + n.x, y, b.y + n.y)
	)


func _commit_mesh(st: SurfaceTool, color: Color, unshaded: bool, shader_code: String = "") -> void:
	st.generate_normals()
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if shader_code != "":
		var sh := Shader.new()
		sh.code = shader_code
		var sm := ShaderMaterial.new()
		sm.shader = sh
		mi.material_override = sm
	else:
		var m := _make_material(color)
		if unshaded:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
	add_child(mi)


func _add_buildings(buildings: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)   # arestas vivas (sem sombreado "esborratado")
	var skipped := 0
	var palette: Array[Color] = [
		Color(0.86, 0.80, 0.68),
		Color(0.80, 0.58, 0.47),
		Color(0.90, 0.86, 0.72),
		Color(0.72, 0.74, 0.78),
		Color(0.88, 0.78, 0.52),
		Color(0.78, 0.66, 0.60),
	]
	var idx := 0
	for b in buildings:
		idx += 1
		var poly := PackedVector2Array()
		for p in b["points"]:
			poly.append(Vector2(p[0], p[1]))
		var h: float = float(b["height"])
		var tris := Geometry2D.triangulate_polygon(poly)
		if tris.is_empty():
			skipped += 1
			continue
		var wall_color: Color = palette[idx % palette.size()]
		# Telhado (mais escuro)
		st.set_color(wall_color.darkened(0.3))
		for i in range(0, tris.size(), 3):
			for k in range(3):
				var v := poly[tris[i + k]]
				st.add_vertex(Vector3(v.x, h, v.y))
		# Paredes
		st.set_color(wall_color)
		for i in range(poly.size()):
			var p1 := poly[i]
			var p2 := poly[(i + 1) % poly.size()]
			_add_quad(
				st,
				Vector3(p1.x, 0.0, p1.y),
				Vector3(p2.x, 0.0, p2.y),
				Vector3(p2.x, h, p2.y),
				Vector3(p1.x, h, p1.y)
			)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _make_building_material()
	add_child(mi)
	# Colisoes: os edificios passam a ser solidos para o carro.
	var shape := mi.mesh.create_trimesh_shape()
	if shape != null:
		shape.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var solid := StaticBody3D.new()
		solid.add_child(cs)
		add_child(solid)
	if skipped > 0:
		print("Edificios ignorados (forma invalida): ", skipped)


func _make_building_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
varying vec3 wpos;
varying vec3 wnorm;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 base = COLOR.rgb;
	float wall = step(abs(wnorm.y), 0.5);
	float along = dot(wpos.xz, vec2(-wnorm.z, wnorm.x));
	float bay = 3.0;
	float floor_h = 3.4;
	vec2 cell = vec2(floor(along / bay), floor(wpos.y / floor_h));
	float fx = fract(along / bay);
	float fy = fract(wpos.y / floor_h);
	float ground = 1.0 - step(floor_h, wpos.y);
	float h = hash(cell + floor(wpos.xz * 0.02) * 7.0);

	// Janelas altas (estilo pombalino) com moldura de pedra
	float win = step(0.32, fx) * step(fx, 0.68) * step(0.16, fy) * step(fy, 0.84);
	float frame = step(0.27, fx) * step(fx, 0.73) * step(0.11, fy) * step(fy, 0.89) - win;
	// Res-do-chao: portas e montras
	float shop = step(0.12, fx) * step(fx, 0.88) * step(fy, 0.80);
	// Cornija (friso) entre andares
	float cornice = step(0.955, fy);

	vec3 stone = vec3(0.86, 0.84, 0.78);
	vec3 glass = mix(vec3(0.09, 0.12, 0.17), vec3(0.28, 0.34, 0.42), h);
	vec3 shutter = vec3(0.16, 0.30, 0.22);
	vec3 c = base;
	if (ground > 0.5) {
		c = mix(stone * 0.92, vec3(0.06, 0.07, 0.08), shop * wall);
	} else {
		c = mix(c, stone, max(frame, cornice) * wall);
		vec3 w = (h > 0.82) ? shutter : glass;
		c = mix(c, w, win * wall);
	}
	// sujidade junto ao chao
	c *= 0.78 + 0.22 * smoothstep(0.0, 2.5, wpos.y);
	// Telhados de telha (terracota)
	float roof = 1.0 - wall;
	vec3 tile = vec3(0.60, 0.29, 0.19) * (0.85 + 0.15 * step(0.5, fract(wpos.x * 2.5)));
	tile *= 0.85 + 0.3 * hash(floor(wpos.xz * 0.05));
	c = mix(c, tile, roof);
	ALBEDO = c;
	float glassy = (ground > 0.5) ? shop * wall : win * wall * step(h, 0.82);
	ROUGHNESS = mix(0.9, 0.15, glassy);
	METALLIC = 0.3 * glassy;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _add_light_and_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 250.0
	sun.shadow_blur = 1.5
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.46, 0.82)
	sky_mat.sky_horizon_color = Color(0.72, 0.83, 0.93)
	sky_mat.ground_horizon_color = Color(0.72, 0.80, 0.86)
	sky_mat.ground_bottom_color = Color(0.45, 0.50, 0.50)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.74, 0.83, 0.92)
	env.fog_density = 0.0008
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _inside_building(pos: Vector2, polys: Array, boxes: Array) -> bool:
	for i in range(boxes.size()):
		var r: Rect2 = boxes[i]
		if r.has_point(pos) and Geometry2D.is_point_in_polygon(pos, polys[i]):
			return true
	return false


func _add_trees(roads: Array, buildings: Array) -> void:
	var polys: Array = []
	var boxes: Array = []
	for bd in buildings:
		var poly := PackedVector2Array()
		for p in bd["points"]:
			poly.append(Vector2(p[0], p[1]))
		if poly.size() < 3:
			continue
		var lo := poly[0]
		var hi := poly[0]
		for v in poly:
			lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
			hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
		polys.append(poly)
		boxes.append(Rect2(lo - Vector2(1.0, 1.0), hi - lo + Vector2(2.0, 2.0)))

	var spots: Array[Vector2] = []
	var side := 1.0
	for road in roads:
		var hw: String = str(road.get("highway", ""))
		if hw.begins_with("motorway") or hw.begins_with("trunk"):
			continue
		var half: float = float(road["width"]) / 2.0
		var pts: Array = road["points"]
		var carry := 12.0
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var seg := a.distance_to(b)
			if seg < 0.01:
				continue
			var u := (b - a) / seg
			var nrm := Vector2(-u.y, u.x)
			var s := carry
			while s < seg:
				var spot := a + u * s + nrm * side * (half + 1.4)
				side = -side
				if not _inside_building(spot, polys, boxes):
					spots.append(spot)
				s += 24.0
			carry = s - seg
	if spots.size() > 1800:
		spots.resize(1800)

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.12
	trunk.bottom_radius = 0.18
	trunk.height = 2.4
	var crown := SphereMesh.new()
	crown.radius = 1.8
	crown.height = 3.6
	var trunk_t: Array[Transform3D] = []
	var crown_t: Array[Transform3D] = []
	for sp in spots:
		var sc := rng_scale(sp)
		var bs := Basis().scaled(Vector3(sc, sc, sc))
		trunk_t.append(Transform3D(bs, Vector3(sp.x, 1.2 * sc, sp.y)))
		crown_t.append(Transform3D(bs, Vector3(sp.x, 3.6 * sc, sp.y)))
	_add_multimesh(trunk, _make_material(Color(0.33, 0.22, 0.13)), trunk_t)
	_add_multimesh(crown, _make_material(Color(0.20, 0.45, 0.20)), crown_t)


## Candeeiros de rua (MultiMesh: muitos candeeiros por um desenho so).
func _add_lamps(roads: Array, buildings: Array) -> void:
	var polys: Array = []
	var boxes: Array = []
	for bd in buildings:
		var poly := PackedVector2Array()
		for p in bd["points"]:
			poly.append(Vector2(p[0], p[1]))
		if poly.size() < 3:
			continue
		var lo := poly[0]
		var hi := poly[0]
		for v in poly:
			lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
			hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
		polys.append(poly)
		boxes.append(Rect2(lo - Vector2(1.0, 1.0), hi - lo + Vector2(2.0, 2.0)))
	var pole_t: Array[Transform3D] = []
	var head_t: Array[Transform3D] = []
	var side := -1.0
	for road in roads:
		var half: float = float(road["width"]) / 2.0
		var pts: Array = road["points"]
		var carry := 6.0
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var seg := a.distance_to(b)
			if seg < 0.01:
				continue
			var u := (b - a) / seg
			var nrm := Vector2(-u.y, u.x)
			var s := carry
			while s < seg:
				var spot := a + u * s + nrm * side * (half + 0.9)
				if not _inside_building(spot, polys, boxes):
					pole_t.append(Transform3D(Basis(), Vector3(spot.x, road_height + 2.2, spot.y)))
					var hp := spot - nrm * side * 0.5
					var yaw := atan2(nrm.x * side, nrm.y * side)
					head_t.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(hp.x, road_height + 4.4, hp.y)))
				side = -side
				s += 30.0
			carry = s - seg
	if pole_t.size() > 1200:
		pole_t.resize(1200)
		head_t.resize(1200)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.09
	pole.height = 4.4
	var head := BoxMesh.new()
	head.size = Vector3(0.35, 0.22, 1.1)
	_add_multimesh(pole, _make_material(Color(0.12, 0.16, 0.14)), pole_t)
	var lamp_mat := _make_material(Color(1.0, 0.92, 0.7))
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.9, 0.65)
	lamp_mat.emission_energy_multiplier = 0.6
	_add_multimesh(head, lamp_mat, head_t)
	print("Candeeiros: ", pole_t.size())


func rng_scale(p: Vector2) -> float:
	# Tamanho "aleatorio" mas estavel, derivado da posicao.
	return 0.8 + 0.5 * absf(sin(p.x * 12.9898 + p.y * 78.233))


func _add_multimesh(mesh: Mesh, mat: Material, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


func _add_fly_camera() -> void:
	var cam := Camera3D.new()
	cam.set_script(load("res://fly_camera.gd"))
	add_child(cam)
	cam.make_current()


func _spawn_car(roads: Array) -> void:
	# Escolhe uma rua com um primeiro troco razoavelmente longo.
	var chosen: Dictionary = {}
	for road in roads:
		var pts: Array = road["points"]
		if pts.size() < 2:
			continue
		var d := Vector2(pts[1][0] - pts[0][0], pts[1][1] - pts[0][1])
		if d.length() > 15.0:
			chosen = road
			break
	if chosen.is_empty():
		_add_fly_camera()
		return
	var cp: Array = chosen["points"]
	var a := Vector2(cp[0][0], cp[0][1])
	var b := Vector2(cp[1][0], cp[1][1])
	var dir := (b - a).normalized()
	var car := CharacterBody3D.new()
	car.set_script(load("res://car.gd"))
	car.set("ground_y", road_height)
	add_child(car)
	# Comeca um pouco depois do inicio da rua, virado para a frente.
	var start := a + dir * 5.0
	car.position = Vector3(start.x, road_height, start.y)
	car.rotation.y = atan2(-dir.x, -dir.y)
	# Instrutor: percurso, instrucoes no ecra e velocimetro.
	var guide := CanvasLayer.new()
	guide.set_script(load("res://route_guide.gd"))
	add_child(guide)
	guide.call("setup", car, roads, road_height, self)
