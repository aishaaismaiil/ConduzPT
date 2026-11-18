extends Node3D
## Placas e sinais de transito, criados a partir das ruas reais (OpenStreetMap):
## - placas com o NOME REAL de cada rua (brancas com moldura preta, como em Lisboa),
##   no inicio e no fim de cada rua;
## - "sentido proibido" a entrada errada das ruas de sentido unico;
## - "limite 50" no inicio das ruas mais compridas.
## Os paus, chapas e discos sao desenhados com MultiMesh (leve para a placa grafica);
## os textos so aparecem quando estas perto (poupa a placa grafica).

const TEXT_RANGE: float = 85.0

var road_height: float = 0.3
var ter = null   # alturas reais (posto pelo city_loader)
var pole_t: Array[Transform3D] = []
var black_t: Array[Transform3D] = []
var white_t: Array[Transform3D] = []
var red_disk_t: Array[Transform3D] = []
var white_disk_t: Array[Transform3D] = []
var bar_t: Array[Transform3D] = []
var plates_by_name: Dictionary = {}   # nome -> posicoes de placas ja postas


func build(roads: Array, h: float) -> void:
	road_height = h
	var n_names := 0
	var n_no_entry := 0
	var n_limit := 0
	for road in roads:
		var pts: Array = road["points"]
		if pts.size() < 2:
			continue
		var half: float = float(road["width"]) / 2.0
		var nm: String = str(road.get("name", ""))
		var oneway: bool = bool(road.get("oneway", false))
		var length := 0.0
		for i in range(pts.size() - 1):
			length += Vector2(pts[i][0], pts[i][1]).distance_to(Vector2(pts[i + 1][0], pts[i + 1][1]))
		if length < 20.0:
			continue
		var a0 := Vector2(pts[0][0], pts[0][1])
		var b0 := Vector2(pts[pts.size() - 1][0], pts[pts.size() - 1][1])
		var u_start := _dir_from(pts, false)   # sentido da rua, no inicio
		var u_end := _dir_from(pts, true)      # sentido da rua, no fim

		# Placas com o nome da rua (viradas para quem circula na rua).
		# No maximo uma por rua a cada 120 m (poupa a placa grafica).
		if nm != "":
			var spots_here: Array = [[a0 + u_start * 6.0 + _right(u_start) * (half + 1.0), u_start]]
			if length > 60.0:
				spots_here.append([b0 - u_end * 6.0 - _right(u_end) * (half + 1.0), u_end])
			for sp in spots_here:
				var spos: Vector2 = sp[0]
				var used: Array = plates_by_name.get(nm, [])
				var too_close := false
				for q in used:
					if spos.distance_to(q) < 120.0:
						too_close = true
						break
				if too_close:
					continue
				used.append(spos)
				plates_by_name[nm] = used
				_name_plate(spos, sp[1], nm)
				n_names += 1

		# Sentido proibido: para quem tentasse entrar pelo fim da rua
		if oneway:
			var w := -u_end
			_round_sign(b0 + w * 4.0 + _right(w) * (half + 0.7), -w, "no_entry")
			n_no_entry += 1

		# Limite de velocidade 50 km/h
		if length > 120.0:
			_round_sign(a0 + u_start * 12.0 + _right(u_start) * (half + 0.7), -u_start, "limit")
			n_limit += 1
			if not oneway:
				var back := -u_end
				_round_sign(b0 + back * 12.0 + _right(back) * (half + 0.7), u_end, "limit")
				n_limit += 1

	_multimesh(_cyl(1.0, 1.0), _mat(Color(0.3, 0.31, 0.33), 0.6), pole_t)
	_multimesh(_box(), _mat(Color(0.05, 0.05, 0.05), 0.0), black_t)
	_multimesh(_box(), _mat(Color(0.96, 0.96, 0.94), 0.0), white_t)
	_multimesh(_cyl(1.0, 1.0), _mat(Color(0.8, 0.06, 0.06), 0.0), red_disk_t)
	_multimesh(_cyl(1.0, 1.0), _mat(Color(0.97, 0.97, 0.97), 0.0), white_disk_t)
	_multimesh(_box(), _mat(Color(0.97, 0.97, 0.97), 0.0), bar_t)
	print("Placas: ", n_names, " placas com nomes de ruas, ", n_no_entry, " sentidos proibidos, ", n_limit, " limites de velocidade")


# ---------------------------------------------------------------- ajudas

## Direcao da rua no inicio (ou no fim), ignorando pontos muito juntos.
func _dir_from(pts: Array, from_end: bool) -> Vector2:
	var n := pts.size()
	var i0 := n - 1 if from_end else 0
	var p0 := Vector2(pts[i0][0], pts[i0][1])
	for k in range(1, n):
		var i := n - 1 - k if from_end else k
		var p := Vector2(pts[i][0], pts[i][1])
		if p.distance_to(p0) > 3.0:
			return (p0 - p).normalized() if from_end else (p - p0).normalized()
	return Vector2(0.0, -1.0)


## Altura do terreno (colinas) num ponto; 0 se o mapa for plano.
func _gh(p: Vector2) -> float:
	if ter != null and bool(ter.get("ok")):
		return float(ter.h2(p))
	return 0.0


## Lado direito de quem segue na direcao u (x = este, z = sul).
func _right(u: Vector2) -> Vector2:
	return Vector2(-u.y, u.x)


## Base com o eixo Y virado para "face" (a frente do sinal) e Z para cima.
func _face_basis(face: Vector2) -> Basis:
	var y := Vector3(face.x, 0.0, face.y).normalized()
	var z := Vector3.UP
	var x := y.cross(z)
	return Basis(x, y, z)


func _pole(pos: Vector2, height: float) -> void:
	var b := Basis().scaled(Vector3(0.045, height, 0.045))
	pole_t.append(Transform3D(b, Vector3(pos.x, _gh(pos) + road_height - 0.1 + height / 2.0, pos.y)))


func _name_plate(pos: Vector2, face: Vector2, nm: String) -> void:
	var w := clampf(float(nm.length()) * 0.1 + 0.4, 1.2, 4.2)
	var y := _gh(pos) + road_height + 2.7
	_pole(pos, 2.7)
	var fb := _face_basis(face)
	black_t.append(Transform3D(fb * Basis().scaled(Vector3(w + 0.1, 0.05, 0.55)), Vector3(pos.x, y, pos.y)))
	white_t.append(Transform3D(fb * Basis().scaled(Vector3(w, 0.07, 0.45)), Vector3(pos.x, y, pos.y)))
	# Texto dos dois lados
	for sd in [1.0, -1.0]:
		var f: Vector2 = face * float(sd)
		var lbl := Label3D.new()
		lbl.text = nm.to_upper()
		lbl.font_size = 34
		lbl.pixel_size = 0.005
		lbl.modulate = Color(0.05, 0.05, 0.05)
		lbl.outline_size = 0
		lbl.double_sided = false
		lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.width = (w - 0.1) / lbl.pixel_size
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.visibility_range_end = TEXT_RANGE
		lbl.position = Vector3(pos.x + f.x * 0.04, y, pos.y + f.y * 0.04)
		lbl.rotation.y = atan2(f.x, f.y)
		lbl.add_to_group("sign_text")
		add_child(lbl)


func _round_sign(pos: Vector2, face: Vector2, kind: String) -> void:
	var y := _gh(pos) + road_height + 2.3
	_pole(pos, 2.3)
	var fb := _face_basis(face)
	var c := Vector3(pos.x, y, pos.y)
	red_disk_t.append(Transform3D(fb * Basis().scaled(Vector3(0.36, 0.03, 0.36)), c))
	if kind == "no_entry":
		bar_t.append(Transform3D(fb * Basis().scaled(Vector3(0.5, 0.05, 0.1)), c))
	else:
		white_disk_t.append(Transform3D(fb * Basis().scaled(Vector3(0.28, 0.045, 0.28)), c))
		var lbl := Label3D.new()
		lbl.text = "50"
		lbl.font_size = 64
		lbl.pixel_size = 0.005
		lbl.modulate = Color(0.05, 0.05, 0.05)
		lbl.outline_size = 0
		lbl.double_sided = false
		lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lbl.visibility_range_end = TEXT_RANGE
		lbl.position = c + Vector3(face.x, 0.0, face.y) * 0.04
		lbl.rotation.y = atan2(face.x, face.y)
		lbl.add_to_group("sign_text")
		add_child(lbl)


func _mat(c: Color, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = 0.5
	return m


func _cyl(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 16
	m.rings = 1
	return m


func _box() -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(1.0, 1.0, 1.0)
	return m


func _multimesh(mesh: Mesh, mat: Material, transforms: Array[Transform3D]) -> void:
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
