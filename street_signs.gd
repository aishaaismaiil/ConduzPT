extends Node3D
## Placas e sinais de transito, criados a partir das ruas reais (OpenStreetMap):
## - placas com o NOME REAL de cada rua (brancas com moldura preta, como em Lisboa),
##   no inicio e no fim de cada rua;
## - "sentido proibido" a entrada errada das ruas de sentido unico;
## - limite de velocidade REAL (maxspeed do OSM: 20/30/40/50/80...) no inicio das ruas;
## - aviso de passagem para peoes (H7, quadrado azul) antes de cada passadeira;
## - aviso de rotunda (D4, disco azul) + cedencia antes de entrar nas rotundas;
## - transito de sentido unico (H3, retangulo azul com seta) no inicio das ruas de sentido unico;
## - proibido estacionar (C15, azul com orla e barra vermelhas) nas ruas principais.
## Os paus, chapas e discos sao desenhados com MultiMesh (leve para a placa grafica);
## os textos so aparecem quando estas perto (poupa a placa grafica).

const TEXT_RANGE: float = 85.0

var road_height: float = 0.3
var ter = null   # alturas reais (posto pelo city_loader)
var loader = null   # o city_loader (para saber onde ha asfalto: os sinais nao vao para o meio da rua)
var pole_t: Array[Transform3D] = []
var black_t: Array[Transform3D] = []
var white_t: Array[Transform3D] = []
var red_disk_t: Array[Transform3D] = []
var white_disk_t: Array[Transform3D] = []
var bar_t: Array[Transform3D] = []
var plates_by_name: Dictionary = {}   # nome -> posicoes de placas ja postas
var blue_t: Array[Transform3D] = []        # chapas azuis quadradas/retangulares
var blue_disk_t: Array[Transform3D] = []   # discos azuis
var red_bar_t: Array[Transform3D] = []     # barra vermelha (proibido estacionar)
var tri_white_t: Array[Transform3D] = []   # triangulos brancos (passadeira)
var tri_red_t: Array[Transform3D] = []     # triangulo de cedencia (orla vermelha)
var arrow_t: Array[Transform3D] = []       # cabecas de seta brancas
var crossings: Array = []                  # [centro, direcao, normal, meia-largura] (do city_loader)
var placed: Dictionary = {}                # grelha de 10 m -> sinais ja postos (para nao amontoar)
var counts: Dictionary = {}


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

		# Limite de velocidade REAL da rua (maxspeed do OSM; sem dados = 50 dentro das localidades)
		var vm = road.get("maxspeed", 50)
		var vmax: int = 50 if vm == null else int(vm)
		if vmax <= 0:
			vmax = 50
		if length > 120.0 or (length > 40.0 and vmax != 50):
			_round_sign(a0 + u_start * 12.0 + _right(u_start) * (half + 0.7), -u_start, "limit", str(vmax))
			n_limit += 1
			if not oneway:
				var back := -u_end
				_round_sign(b0 + back * 12.0 + _right(back) * (half + 0.7), u_end, "limit", str(vmax))
				n_limit += 1

		# Sentido unico (H3): no inicio da rua, para quem entra
		if oneway and length > 30.0:
			var hp := a0 + u_start * 8.0 + _right(u_start) * (half + 0.7)
			if _free(hp, 6.0):
				_one_way_sign(hp, -u_start)
				_count("sentido unico")

		# Proibido estacionar (C15) nas ruas principais, a cada ~150 m
		var hw_type: String = str(road.get("highway", ""))
		if hw_type in ["primary", "primary_link", "secondary", "trunk"] and length > 80.0:
			var acc := 0.0
			var next_at := 40.0
			for i in range(pts.size() - 1):
				var pa := Vector2(pts[i][0], pts[i][1])
				var pb := Vector2(pts[i + 1][0], pts[i + 1][1])
				var sl := pa.distance_to(pb)
				while sl > 0.01 and next_at < acc + sl and next_at < length - 30.0:
					var uu := (pb - pa) / sl
					var sp := pa.lerp(pb, (next_at - acc) / sl) + _right(uu) * (half + 0.7)
					if _free(sp, 8.0):
						_no_parking_sign(sp, -uu)
						_count("proibido estacionar")
					next_at += 150.0
				acc += sl

	_roundabout_signs(roads)
	_crossing_signs()
	_direction_signs(roads)
	var blue := _mat(Color(0.05, 0.25, 0.62), 0.0)
	_multimesh(_box(), blue, blue_t)
	_multimesh(_cyl(1.0, 1.0), blue, blue_disk_t)
	_multimesh(_box(), _mat(Color(0.8, 0.06, 0.06), 0.0), red_bar_t)
	_multimesh(_tri(), _mat(Color(0.97, 0.97, 0.97), 0.0), tri_white_t)
	_multimesh(_tri(), _mat(Color(0.8, 0.06, 0.06), 0.0), tri_red_t)
	_multimesh(_tri(), _mat(Color(0.97, 0.97, 0.97), 0.0), arrow_t)
	_multimesh(_cyl(1.0, 1.0), _mat(Color(0.3, 0.31, 0.33), 0.6), pole_t)
	_multimesh(_box(), _mat(Color(0.05, 0.05, 0.05), 0.0), black_t)
	_multimesh(_box(), _mat(Color(0.96, 0.96, 0.94), 0.0), white_t)
	_multimesh(_cyl(1.0, 1.0), _mat(Color(0.8, 0.06, 0.06), 0.0), red_disk_t)
	_multimesh(_cyl(1.0, 1.0), _mat(Color(0.97, 0.97, 0.97), 0.0), white_disk_t)
	_multimesh(_box(), _mat(Color(0.97, 0.97, 0.97), 0.0), bar_t)
	print("Placas: ", n_names, " placas com nomes de ruas, ", n_no_entry, " sentidos proibidos, ", n_limit, " limites de velocidade, outros: ", counts)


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
	if _bad(pos):
		return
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


func _round_sign(pos: Vector2, face: Vector2, kind: String, txt: String = "50") -> void:
	if _bad(pos):
		return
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
		lbl.text = txt
		lbl.font_size = 64 if txt.length() < 3 else 50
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


# ---------------------------------------------------------------- sinais novos

## true se o sinal cairia em cima de uma rua (acontecia nas avenidas com as faixas separadas).
func _bad(pos: Vector2) -> bool:
	return loader != null and bool(loader.call("on_asphalt", pos, 0.35))


func _count(k: String) -> void:
	counts[k] = int(counts.get(k, 0)) + 1


## true se nao houver outro sinal a menos de "dist" metros (e regista este).
func _free(p: Vector2, dist: float) -> bool:
	var gc := Vector2i(floori(p.x / 10.0), floori(p.y / 10.0))
	for gx in range(gc.x - 1, gc.x + 2):
		for gz in range(gc.y - 1, gc.y + 2):
			for q in placed.get(Vector2i(gx, gz), []):
				var qv: Vector2 = q
				if qv.distance_squared_to(p) < dist * dist:
					return false
	if not placed.has(gc):
		placed[gc] = []
	placed[gc].append(p)
	return true


## Peca no plano do sinal: "fb" vira Y para a frente; x = lado, z = cima.
func _on_sign(fb: Basis, c: Vector3, face: Vector2, fwd: float, sx: float, sz: float, depth: float, dx: float = 0.0, dz: float = 0.0, rot: float = 0.0) -> Transform3D:
	var off := fb.x * dx + fb.z * dz + Vector3(face.x, 0.0, face.y) * fwd
	return Transform3D(fb * Basis(Vector3(0, 1, 0), rot) * Basis().scaled(Vector3(sx, depth, sz)), c + off)


## H7 - passagem para peoes: quadrado azul com triangulo branco (antes de cada passadeira).
func _crossing_signs() -> void:
	for cs in crossings:
		var q0: Vector2 = cs[0]
		var su: Vector2 = cs[1]
		var hw: float = float(cs[3])
		for sd in [-1.0, 1.0]:
			# do lado direito de quem chega, 3 m antes da passadeira
			var dir_in: Vector2 = su * float(sd)
			var pos: Vector2 = q0 - dir_in * 3.0 + _right(dir_in) * (hw + 0.8)
			if _bad(pos) or not _free(pos, 4.0):
				continue
			var face := -dir_in
			var y := _gh(pos) + road_height + 2.3
			_pole(pos, 2.3)
			var fb := _face_basis(face)
			var c := Vector3(pos.x, y, pos.y)
			blue_t.append(_on_sign(fb, c, face, 0.0, 0.6, 0.6, 0.03))
			tri_white_t.append(_on_sign(fb, c, face, 0.025, 0.46, 0.4, 0.02, 0.0, -0.02))
			# o "peao": um traco escuro no meio do triangulo
			black_t.append(_on_sign(fb, c, face, 0.04, 0.05, 0.2, 0.01, 0.0, -0.06))
			_count("passadeira")


## PLACAS AZUIS DE DIRECAO com os destinos reais (tag "destination" do OSM: "Norte; Aeroporto;
## 2.a Circular"...), no inicio das saidas e ramais das vias rapidas e antes dos cruzamentos.
## Ex.: ramal da Av. Marechal Antonio de Spinola -> "A1 | 2.a Circular / Norte / Aeroporto".
func _direction_signs(roads: Array) -> void:
	for road in roads:
		var dest := str(road.get("dest", ""))
		if dest == "":
			continue
		var pts: Array = road["points"]
		if pts.size() < 2:
			continue
		var half: float = float(road["width"]) / 2.0
		var u := _dir_from(pts, false)
		var a0 := Vector2(pts[0][0], pts[0][1])
		var pos := a0 + u * 6.0 + _right(u) * (half + 1.4)
		if _bad(pos) or not _free(pos, 35.0):
			continue
		var lines: Array = []
		for d in dest.split(";"):
			var t := str(d).strip_edges()
			if t != "" and lines.size() < 4:
				lines.append(t)
		var ref := str(road.get("dest_ref", "")).replace(";", "  ").to_upper()
		_blue_panel(pos, -u, lines, ref)
		_count("placa azul de direcao")


func _blue_panel(pos: Vector2, face: Vector2, lines: Array, ref: String) -> void:
	var n := lines.size() + (1 if ref != "" else 0)
	var w := 3.0
	var h := 0.42 * float(n) + 0.3
	var y := _gh(pos) + road_height + 2.4 + h / 2.0
	# dois postes
	var side := Vector2(-face.y, face.x)
	for sx in [-1.0, 1.0]:
		var pp: Vector2 = pos + side * (w * 0.4 * float(sx))
		_pole(pp, 2.4 + h)
	var fb := _face_basis(face)
	var c := Vector3(pos.x, y, pos.y)
	white_t.append(_on_sign(fb, c, face, -0.01, w + 0.08, h + 0.08, 0.04))   # orla branca
	blue_t.append(_on_sign(fb, c, face, 0.0, w, h, 0.05))
	var txt := ""
	if ref != "":
		txt += ref + "\n"
	txt += "\n".join(PackedStringArray(lines))
	for sd in [1.0, -1.0]:
		if sd < 0.0:
			continue   # so de frente (atras fica a chapa)
		var lbl := Label3D.new()
		lbl.text = txt
		lbl.font_size = 48
		lbl.pixel_size = 0.0055
		lbl.modulate = Color(1, 1, 1)
		lbl.outline_size = 0
		lbl.double_sided = false
		lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lbl.line_spacing = 2.0
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		lbl.width = (w - 0.3) / lbl.pixel_size
		lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl.visibility_range_end = 160.0
		lbl.position = c + Vector3(face.x, 0.0, face.y) * 0.05
		lbl.rotation.y = atan2(face.x, face.y)
		lbl.add_to_group("sign_text")
		add_child(lbl)


## D4 (rotunda) + B1 (cedencia) a entrada das rotundas.
func _roundabout_signs(roads: Array) -> void:
	var ring: Dictionary = {}
	for road in roads:
		if bool(road.get("roundabout", false)):
			for p in road["points"]:
				ring[Vector2i(roundi(float(p[0]) * 2.0), roundi(float(p[1]) * 2.0))] = true
	if ring.is_empty():
		return
	for road in roads:
		if bool(road.get("roundabout", false)):
			continue
		var pts: Array = road["points"]
		if pts.size() < 2:
			continue
		var half: float = float(road["width"]) / 2.0
		var oneway: bool = bool(road.get("oneway", false))
		for at_end in [true, false]:
			if oneway and not at_end:
				continue   # sentido unico: so se entra na rotunda pelo fim
			var pe: Array = pts[pts.size() - 1] if at_end else pts[0]
			var key := Vector2i(roundi(float(pe[0]) * 2.0), roundi(float(pe[1]) * 2.0))
			if not ring.has(key):
				continue
			var endp := Vector2(float(pe[0]), float(pe[1]))
			var u := _dir_from(pts, at_end)   # sentido de quem vai para a rotunda
			if not at_end:
				u = -u
			var pos := endp - u * 14.0 + _right(u) * (half + 0.7)
			if _bad(pos) or not _free(pos, 5.0):
				continue
			var face := -u
			var y := _gh(pos) + road_height + 2.5
			_pole(pos, 2.5)
			var fb := _face_basis(face)
			var c := Vector3(pos.x, y, pos.y)
			# disco azul com anel branco (as setas da rotunda)
			blue_disk_t.append(_on_sign(fb, c, face, 0.0, 0.34, 0.34, 0.03))
			white_disk_t.append(_on_sign(fb, c, face, 0.004, 0.22, 0.22, 0.03))
			blue_disk_t.append(_on_sign(fb, c, face, 0.008, 0.15, 0.15, 0.03))
			for k in range(3):
				var a := TAU * float(k) / 3.0
				arrow_t.append(_on_sign(fb, c, face, 0.012, 0.1, 0.1, 0.02, cos(a) * 0.185, sin(a) * 0.185, PI - a))
			# cedencia por baixo (triangulo invertido, orla vermelha)
			tri_red_t.append(_on_sign(fb, c, face, 0.0, 0.62, 0.54, 0.03, 0.0, -0.62, PI))
			tri_white_t.append(_on_sign(fb, c, face, 0.01, 0.46, 0.4, 0.03, 0.0, -0.6, PI))
			_count("rotunda")


## H3 - transito de sentido unico: retangulo azul ao alto com seta branca para cima.
func _one_way_sign(pos: Vector2, face: Vector2) -> void:
	if _bad(pos):
		return
	var y := _gh(pos) + road_height + 2.3
	_pole(pos, 2.3)
	var fb := _face_basis(face)
	var c := Vector3(pos.x, y, pos.y)
	blue_t.append(_on_sign(fb, c, face, 0.0, 0.42, 0.7, 0.03))
	white_t.append(_on_sign(fb, c, face, 0.02, 0.08, 0.36, 0.02, 0.0, -0.08))
	arrow_t.append(_on_sign(fb, c, face, 0.02, 0.24, 0.2, 0.02, 0.0, 0.18))


## C15 - proibido estacionar: disco azul com orla e barra vermelhas.
func _no_parking_sign(pos: Vector2, face: Vector2) -> void:
	if _bad(pos):
		return
	var y := _gh(pos) + road_height + 2.3
	_pole(pos, 2.3)
	var fb := _face_basis(face)
	var c := Vector3(pos.x, y, pos.y)
	red_disk_t.append(_on_sign(fb, c, face, 0.0, 0.32, 0.32, 0.03))
	blue_disk_t.append(_on_sign(fb, c, face, 0.006, 0.25, 0.25, 0.03))
	red_bar_t.append(_on_sign(fb, c, face, 0.03, 0.5, 0.07, 0.02, 0.0, 0.0, PI / 4.0))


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


## Triangulo de lado 1 (bico para cima no plano do sinal: eixo Z), espessura 1 no eixo Y.
func _tri() -> ArrayMesh:
	var pm := PrismMesh.new()
	pm.size = Vector3(1.0, 1.0, 1.0)
	var arr: Array = pm.get_mesh_arrays()
	var rot := Basis(Vector3.RIGHT, PI / 2.0)   # bico (+Y) passa a apontar para cima (+Z)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in range(vs.size()):
		vs[i] = rot * vs[i]
		ns[i] = rot * ns[i]
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TANGENT] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _box() -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(1.0, 1.0, 1.0)
	return m


func _multimesh(mesh: Mesh, mat: Material, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	# Por blocos de 160 m (so se desenham os sinais perto) e sem sombra: antes eram milhares de
	# sinais desenhados sempre, mesmo a quilometros, e o jogo ficava lentissimo.
	if loader != null and loader.has_method("_add_multimesh_chunked"):
		loader.call("_add_multimesh_chunked", mesh, mat, transforms, [], false, 250.0, "chunk_obj")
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
