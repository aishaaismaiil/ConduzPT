extends CanvasLayer
## Instrutor do ConduzPT (prototipo): escolhe um destino, calcula o percurso
## pelas ruas reais, da instrucoes no ecra (e por voz, se houver voz
## portuguesa no sistema), conta pontos e recalcula se te perderes.
## Teclas: P = novo percurso, T = repor o carro no percurso, J = mapa grande, L = linha amarela na estrada.
## Verifica tambem o pisca antes de cada curva e soma as infracoes do carro.

var car: Node3D
var world: Node3D
var roads: Array = []
var road_height: float = 0.3

var astar := AStar2D.new()
var key_to_id: Dictionary = {}
var id_to_pos: Array[Vector2] = []
var adj: Dictionary = {}          # id -> Dictionary(vizinho -> true)
var out: Dictionary = {}          # id -> Dictionary(vizinhos para onde se pode seguir)
var edge_name: Dictionary = {}    # Vector2i(a, b) -> nome da rua
var edge_width: Dictionary = {}   # Vector2i(a, b) -> largura da rua (m)
var edge_limit: Dictionary = {}   # Vector2i(a, b) -> limite de velocidade (km/h)
var map_data: Dictionary = {}     # o JSON completo (lugares, semaforos, ...), posto pelo city_loader
var places: Array = []            # lugares com nome reais (pracas, bairros)
var lights: Node3D
var terrain = null               # alturas reais (posto pelo city_loader)
var trams: Node = null           # eletricos (postos pelo city_loader)
var edge_surface: Dictionary = {} # Vector2i(a, b) -> "asphalt" ou "sett"
var cur_surface: String = "asphalt"
var cur_limit: float = 50.0
var limit_timer: float = 0.0
var fine_cooldown: float = 0.0
var over_time: float = 0.0
var wrong_time: float = 0.0
var start_name: String = ""
# Escolhas do menu inicial (postas pelo city_loader antes do setup)
var route_mode: String = "aleatorio"   # "exame", "ida_volta", "aleatorio", "livre"
var start_point: Vector2 = Vector2.ZERO
var start_label: String = ""
var dest_point: Vector2 = Vector2.ZERO
var dest_label: String = ""
var going_back: bool = false
var edge_round: Dictionary = {}   # Vector2i(a, b) -> true se o troco e de uma rotunda
var edge_tram: Dictionary = {}    # Vector2i(a, b) -> true se tem carris de eletrico
var edge_hw: Dictionary = {}      # Vector2i(a, b) -> tipo de via do OSM (residential, trunk_link...)
var traps: Array = []
var faults_at_start: int = 0       # faltas que ja havia quando o percurso comecou
var fault_marks: Array = []        # onde foram as faltas deste percurso (vermelho no mapa)
var report_label: Label            # relatorio do exame / resultado da aula
var report_time: float = 0.0
var lesson_text: String = ""
const LESSONS: Dictionary = {
	"aula_rotunda": ["Aula: rotundas", "Nas rotundas: abrande, ceda a passagem a quem já circula, escolha a faixa conforme a saída e ligue o pisca à direita antes de sair."],
	"aula_prioridade": ["Aula: prioridades", "Nos cruzamentos sem sinais, quem vem da sua direita tem prioridade. Abrande e olhe para a direita."],
	"aula_stop": ["Aula: STOP e cedência", "No STOP pare completamente antes da linha. Na cedência abrande e ceda a passagem."],
	"aula_subida": ["Aula: subidas e descidas", "Nas subidas use o travão de mão para arrancar sem descair. Nas descidas use uma mudança baixa."],
	"aula_faixas": ["Aula: escolher a faixa certa", "Nas avenidas com várias faixas, escolha a faixa a tempo e use o pisca para mudar."],
}             # ZONAS ARMADILHA do percurso: {pos, text, said}
var edge_lanes: Dictionary = {}   # Vector2i(a, b) -> numero de faixas nesse sentido
var lane_warned: bool = false
var blink_ok: bool = false        # o pisca certo esteve ligado perto da manobra
var round_tip: bool = false

var steps: Array = []
var step_i: int = 0
var said_far: bool = false
var said_near: bool = false
var arrived_timer: float = 0.0
var r_was_down: bool = false
var t_was_down: bool = false
var j_was_down: bool = false
var map_t: float = 0.0
var l_was_down: bool = false
var cur_street: String = ""        # nome da rua onde estas (aparece no ecra)
var show_route_line: bool = false   # tecla L: linha do percurso na estrada (por defeito so no mapa)
var voice: String = ""

var route_ids: PackedInt64Array = PackedInt64Array()
var route_pts: PackedVector2Array = PackedVector2Array()
var route_len: float = 0.0
var dest_pos: Vector2 = Vector2.ZERO
var dest_name: String = ""
var route_time: float = 0.0
var speeding_time: float = 0.0
var off_route_time: float = 0.0
var crashes_at_start: int = 0
var penalty_at_start: int = 0
var said_blink: bool = false
var score: int = 0

var minimap: Control
var traffic: Node3D
var info_label: Label
var speed_label: Label
var score_label: Label
var help_label: Label
var route_mesh: MeshInstance3D
var marker: MeshInstance3D
var rng := RandomNumberGenerator.new()


func setup(car_node: Node3D, roads_data: Array, height: float, world_node: Node3D) -> void:
	car = car_node
	roads = roads_data
	road_height = height
	world = world_node
	rng.randomize()
	voice = _find_voice()
	_build_graph()
	_load_places()
	_build_hud()
	_new_route()
	print("Instrutor: ", id_to_pos.size(), " pontos, ", steps.size(), " passos, ", places.size(), " lugares com nome, voz: ", voice if voice != "" else "nenhuma")
	lights = Node3D.new()
	lights.set_script(load("res://traffic_lights.gd"))
	world.add_child(lights)
	lights.call("setup", self, map_data.get("signals", []), map_data.get("stops", []))
	traffic = Node3D.new()
	traffic.set_script(load("res://traffic.gd"))
	world.add_child(traffic)
	traffic.call("setup", self)


# ---------------------------------------------------------------- grafo

func _get_id(p: Vector2) -> int:
	var key := Vector2i(roundi(p.x * 100.0), roundi(p.y * 100.0))
	if key_to_id.has(key):
		return key_to_id[key]
	var id := id_to_pos.size()
	key_to_id[key] = id
	id_to_pos.append(p)
	adj[id] = {}
	out[id] = {}
	astar.add_point(id, p)
	return id


func _build_graph() -> void:
	for road in roads:
		var oneway: bool = bool(road.get("oneway", false))
		var nm: String = str(road.get("name", ""))
		var wd: float = float(road.get("width", 6.0))
		var lim: float = float(road.get("maxspeed", 50))
		var surf: String = str(road.get("surface", "asphalt"))
		var is_round: bool = bool(road.get("roundabout", false))
		var l_fw: int = int(road.get("lanes_fw", 1))
		var l_bw: int = int(road.get("lanes_bw", 0 if oneway else 1))
		var prev := -1
		for p in road["points"]:
			var id := _get_id(Vector2(p[0], p[1]))
			if prev != -1 and prev != id:
				astar.connect_points(prev, id, not oneway)
				edge_name[Vector2i(prev, id)] = nm
				edge_width[Vector2i(prev, id)] = wd
				edge_width[Vector2i(id, prev)] = wd
				edge_limit[Vector2i(prev, id)] = lim
				edge_limit[Vector2i(id, prev)] = lim
				edge_surface[Vector2i(prev, id)] = surf
				edge_surface[Vector2i(id, prev)] = surf
				edge_lanes[Vector2i(prev, id)] = maxi(l_fw, 1)
				edge_lanes[Vector2i(id, prev)] = maxi(l_bw, 1)
				if is_round:
					edge_round[Vector2i(prev, id)] = true
				if bool(road.get("tram", false)):
					edge_tram[Vector2i(prev, id)] = true
					edge_tram[Vector2i(id, prev)] = true
				edge_hw[Vector2i(prev, id)] = str(road.get("highway", ""))
				edge_hw[Vector2i(id, prev)] = str(road.get("highway", ""))
				if not oneway:
					edge_name[Vector2i(id, prev)] = nm
				adj[prev][id] = true
				adj[id][prev] = true
				out[prev][id] = true
				if not oneway:
					out[id][prev] = true
			prev = id


## Lugares com nome (pracas, bairros) que servem de destino ao instrutor.
func _load_places() -> void:
	for pl in map_data.get("places", []):
		var pos := Vector2(float(pl["pos"][0]), float(pl["pos"][1]))
		var id := _closest_id(pos)
		if id_to_pos[id].distance_to(pos) > 120.0 or adj[id].size() < 2:
			continue
		places.append({"name": str(pl["name"]), "pos": pos, "id": id})


## A rua (troco a -> b) mais perto de p. Devolve Vector2i(-1, -1) se nao houver.
func nearest_edge(p: Vector2) -> Vector2i:
	var n := _closest_id(p)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for m in adj[n].keys():
		var a := id_to_pos[n]
		var b := id_to_pos[int(m)]
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
		if d < best_d:
			best_d = d
			best = Vector2i(n, int(m))
	var w: float = float(edge_width.get(best, 6.0))
	if best_d > w / 2.0 + 2.0:
		return Vector2i(-1, -1)
	return best


func _find_voice() -> String:
	# Sem a opcao "Texto para fala" ligada nas Definicoes do Projeto, o Godot
	# da erro ao pedir as vozes. Nesse caso o instrutor fica so com texto.
	if not bool(ProjectSettings.get_setting("audio/general/text_to_speech", false)):
		return ""
	var fallback := ""
	for v in DisplayServer.tts_get_voices():
		var lang := str(v.get("language", "")).replace("-", "_").to_lower()
		if lang.begins_with("pt_pt"):
			return str(v.get("id", ""))
		if lang.begins_with("pt") and fallback == "":
			fallback = str(v.get("id", ""))
	return fallback


func _closest_id(p: Vector2) -> int:
	var best := 0
	var best_d := INF
	for i in range(id_to_pos.size()):
		var d := id_to_pos[i].distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


# ---------------------------------------------------------------- ecra

func _style_label(l: Label, size: int) -> void:
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	l.add_theme_constant_override("outline_size", 8)


func _build_hud() -> void:
	info_label = Label.new()
	info_label.position = Vector2(24.0, 18.0)
	_style_label(info_label, 30)
	add_child(info_label)
	speed_label = Label.new()
	_style_label(speed_label, 34)
	add_child(speed_label)
	score_label = Label.new()
	_style_label(score_label, 28)
	add_child(score_label)
	help_label = Label.new()
	help_label.text = "H: teclas    J: mapa grande    O: sair/entrar no carro    L: linha do percurso    P: novo percurso    T: repor o carro"
	_style_label(help_label, 16)
	add_child(help_label)
	report_label = Label.new()
	_style_label(report_label, 20)
	report_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	report_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.09, 0.88)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(18)
	report_label.add_theme_stylebox_override("normal", sb)
	report_label.visible = false
	add_child(report_label)
	minimap = Control.new()
	minimap.set_script(load("res://minimap.gd"))
	minimap.set("guide", self)
	minimap.clip_contents = true
	minimap.size = Vector2(210.0, 210.0)
	add_child(minimap)


func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


func _say(text: String) -> void:
	if voice == "":
		return
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(text, voice)


# ---------------------------------------------------------------- percurso

func _turn_text(ang: float) -> String:
	var a := absf(ang)
	if a < 25.0:
		return ""
	var side := "direita" if ang > 0.0 else "esquerda"
	if a > 150.0:
		return "faça inversão de marcha"
	if a > 60.0:
		return "vire à " + side
	return "vire ligeiramente à " + side


## Percurso de exame: partida -> rotunda mais perto -> supermercado/centro comercial (se houver)
## -> volta a partida. Assim treina-se o que mais sai no exame: rotundas, faixas, cruzamentos.
func _exam_path(start_id: int) -> PackedInt64Array:
	var sp := id_to_pos[start_id]
	var via: Array[int] = []
	# rotunda mais perto (ate 1,5 km)
	var best_r := -1
	var best_d := 1500.0
	for e in edge_round.keys():
		var ev: Vector2i = e
		var a: int = ev.x
		var d := id_to_pos[a].distance_to(sp)
		if d < best_d and d > 80.0:
			best_d = d
			best_r = a
	if best_r != -1:
		via.append(best_r)
	# um supermercado / centro comercial (ex.: Continente) ou outro lugar com nome
	var best_p := -1
	var best_pd := INF
	for pl in places:
		var nm := str(pl["name"]).to_lower()
		var pid: int = int(pl["id"])
		var d2 := id_to_pos[pid].distance_to(sp)
		var bonus := 0.0 if (nm.contains("continente") or nm.contains("pingo") or nm.contains("lidl") or nm.contains("auchan")) else 600.0
		if d2 > 250.0 and d2 < 1800.0 and d2 + bonus < best_pd:
			best_pd = d2 + bonus
			best_p = pid
	if best_p != -1:
		via.append(best_p)
	via.append(start_id)
	var path := PackedInt64Array([start_id])
	var cur := start_id
	for v in via:
		var seg := astar.get_id_path(cur, v)
		if seg.size() < 2:
			continue
		for k in range(1, seg.size()):
			path.append(seg[k])
		cur = v
	return path if path.size() > 3 else PackedInt64Array()


## No da rotunda com uma saida (rua que sai da rotunda)?
func _has_exit(n: int) -> bool:
	for m in out[n].keys():
		if not edge_round.has(Vector2i(n, int(m))):
			return true
	return false


func _ordinal(k: int) -> String:
	return "%d.ª" % k


## Cria as instrucoes: viragens, faixas a usar, rotundas (com a saida certa) e pisca.
func _build_steps(path: PackedInt64Array) -> void:
	var i := 1
	while i < path.size() - 1:
		var n := int(path[i])
		var e_in := Vector2i(int(path[i - 1]), n)
		var e_out := Vector2i(n, int(path[i + 1]))
		# --- Rotunda: conta as saidas ate a nossa
		if not edge_round.has(e_in) and edge_round.has(e_out):
			var exits := 0
			var j := i + 1
			while j < path.size() - 1 and edge_round.has(Vector2i(int(path[j]), int(path[j + 1]))):
				if _has_exit(int(path[j])):
					exits += 1
				j += 1
			var taken := exits + 1
			var out_name: String = str(edge_name.get(Vector2i(int(path[j]), int(path[mini(j + 1, path.size() - 1)])), ""))
			var lanes_r: int = int(edge_lanes.get(e_out, 1))
			var text := "na rotunda, saia na " + _ordinal(taken) + " saída"
			if out_name != "":
				text += " (" + out_name + ")"
			if lanes_r >= 2:
				if taken <= 1:
					text += ". Use a faixa da direita"
				else:
					text += ". Pode usar a faixa interior, mas passe para a direita antes de sair"
			steps.append({"pos": id_to_pos[n], "text": text, "last": false, "blink": 0, "lane": 0, "round": true})
			if j < path.size() - 1:
				steps.append({"pos": id_to_pos[int(path[j])], "text": "saia da rotunda com pisca à direita" + ((", " + out_name) if out_name != "" else ""),
					"last": false, "blink": 1, "lane": 0, "round": false})
			i = j + 1
			continue
		# --- Viragem normal num cruzamento
		if adj[n].size() >= 3 and not edge_round.has(e_in):
			var a: Vector2 = id_to_pos[int(path[i - 1])]
			var b: Vector2 = id_to_pos[n]
			var c: Vector2 = id_to_pos[int(path[i + 1])]
			var text := _turn_text(rad_to_deg((b - a).angle_to(c - b)))
			if text != "":
				var blink := _blink_needed(text)
				var lane := 0
				# Mais de uma faixa no nosso sentido? Diz para que faixa mudar.
				if int(edge_lanes.get(e_in, 1)) >= 2 and blink != 0:
					lane = blink
					text = "mude para a faixa da " + ("esquerda" if blink == -1 else "direita") + " e " + text
				var nm: String = str(edge_name.get(e_out, ""))
				if nm != "":
					text += ", " + nm
				steps.append({"pos": b, "text": text, "last": false, "blink": blink, "lane": lane, "round": false})
		i += 1


## Esta na faixa certa? side: -1 esquerda, 1 direita. Usa a rua onde o carro esta.
func _in_lane(p: Vector2, side: int) -> bool:
	var e := nearest_edge(p)
	if e.x == -1:
		return true
	var a := id_to_pos[e.x]
	var dir := (id_to_pos[e.y] - a).normalized()
	var off := (p - a).dot(Vector2(-dir.y, dir.x))   # positivo = a direita do eixo da rua
	var half: float = float(edge_width.get(e, 6.0)) / 2.0
	var two_way: bool = out[e.y].has(e.x)
	var mid := half / 2.0 if two_way else 0.0
	return off < mid if side == -1 else off > mid


## -1 = precisa do pisca esquerdo, 1 = direito, 0 = nao precisa.
func _blink_needed(text: String) -> int:
	if text.begins_with("vire"):
		return -1 if text.contains("esquerda") else 1
	return 0


func _new_route() -> void:
	if route_mesh != null:
		route_mesh.queue_free()
		route_mesh = null
	if marker != null:
		marker.queue_free()
		marker = null
	steps.clear()
	step_i = 0
	said_far = false
	said_near = false
	arrived_timer = 0.0
	route_time = 0.0
	speeding_time = 0.0
	off_route_time = 0.0
	route_len = 0.0
	crashes_at_start = int(car.get("crashes"))
	penalty_at_start = int(car.get("penalty"))
	said_blink = false
	route_pts = PackedVector2Array()
	route_ids = PackedInt64Array()

	var p := Vector2(car.position.x, car.position.z)
	var start_id := _closest_id(p)
	var path := PackedInt64Array()
	var place_name := ""
	lane_warned = false
	round_tip = false
	start_name = ""
	var best_sd := 250.0
	for pl in places:
		var ppos: Vector2 = pl["pos"]
		var sd := ppos.distance_to(p)
		if sd < best_sd:
			best_sd = sd
			start_name = str(pl["name"])

	faults_at_start = (car.get("faults_log") as Array).size()
	fault_marks.clear()
	lesson_text = ""
	if route_mode.begins_with("aula_"):
		path = _lesson_path(start_id, route_mode)
		if not path.is_empty():
			var ls: Array = LESSONS.get(route_mode, ["Aula", ""])
			place_name = str(ls[0])
			lesson_text = str(ls[1])
	match route_mode:
		"livre":
			info_label.text = "Condução livre: explore à vontade.\nAs regras contam na mesma!"
			dest_name = ""
			return
		"exame":
			path = _exam_path(start_id)
			if not path.is_empty():
				place_name = (start_label if start_label != "" else "o ponto de partida") + " (fim do percurso de exame)"
		"ida_volta":
			var target := start_point if going_back else dest_point
			var tid := _closest_id(target)
			if tid != start_id:
				path = astar.get_id_path(start_id, tid)
				place_name = start_label if going_back else dest_label
			going_back = not going_back

	# Percurso aleatorio: um lugar com nome real (praca, bairro...) ou, se nao houver, um ponto ao calhas
	if path.is_empty():
		var order := range(places.size())
		order.shuffle()
		for k in order:
			var pl: Dictionary = places[k]
			var pid: int = int(pl["id"])
			var dist := id_to_pos[start_id].distance_to(id_to_pos[pid])
			if dist < 300.0 or dist > 1400.0 or str(pl["name"]) == start_name:
				continue
			var candidate := astar.get_id_path(start_id, pid)
			if candidate.size() > 3:
				path = candidate
				place_name = str(pl["name"])
				break
	for attempt in range(300):
		if not path.is_empty():
			break
		var cand := rng.randi_range(0, id_to_pos.size() - 1)
		var dist := id_to_pos[start_id].distance_to(id_to_pos[cand])
		var lo := 300.0 if attempt < 150 else 120.0
		if dist < lo or dist > 900.0:
			continue
		if adj[cand].size() < 2:
			continue
		var candidate := astar.get_id_path(start_id, cand)
		if candidate.size() > 3:
			path = candidate
			break
	if path.is_empty():
		info_label.text = "Sem percurso. Carrega em P para tentar outra vez."
		return
	route_ids = path
	_build_steps(path)
	var last_pos: Vector2 = id_to_pos[int(path[path.size() - 1])]
	steps.append({"pos": last_pos, "text": "chegue ao destino", "last": true})
	dest_pos = last_pos
	dest_name = place_name
	if dest_name == "":
		dest_name = str(edge_name.get(Vector2i(int(path[path.size() - 2]), int(path[path.size() - 1])), ""))
	for id in path:
		route_pts.append(id_to_pos[int(id)])
	for k in range(route_pts.size() - 1):
		route_len += route_pts[k].distance_to(route_pts[k + 1])

	_find_traps(path)
	_draw_route(path)
	_make_marker(last_pos)
	if lesson_text != "":
		car.call("warn", place_name + ": " + lesson_text, 0)
		car.set("warn_time", 10.0)
		_say(lesson_text)
	elif place_name != "":
		var from_txt := (" de " + start_name) if start_name != "" else ""
		car.call("warn", "Novo percurso" + from_txt + " até " + place_name + ".", 0)
		_say("Vamos" + from_txt + " até " + place_name + ".")
	else:
		_say("Novo percurso. Siga as instruções.")


# ---------------------------------------------------------------- aulas e exame

## Percurso curto (250-900 m) que passa pelo que a aula treina.
func _lesson_path(start_id: int, kind: String) -> PackedInt64Array:
	for attempt in range(300):
		var cand := rng.randi_range(0, id_to_pos.size() - 1)
		var dist := id_to_pos[start_id].distance_to(id_to_pos[cand])
		if dist < 250.0 or dist > 900.0:
			continue
		var p := astar.get_id_path(start_id, cand)
		if p.size() >= 4 and _path_has(p, kind):
			return p
	return PackedInt64Array()


func _path_has(path: PackedInt64Array, kind: String) -> bool:
	var stops: Array = map_data.get("stops", [])
	var signals: Array = map_data.get("signals", [])
	var n_lanes := 0
	for j in range(path.size() - 1):
		var a := int(path[j])
		var b := int(path[j + 1])
		var e := Vector2i(a, b)
		var pa: Vector2 = id_to_pos[a]
		var pb: Vector2 = id_to_pos[b]
		match kind:
			"aula_rotunda":
				if edge_round.get(e, false):
					return true
			"aula_subida":
				var seg := pa.distance_to(pb)
				if seg > 15.0 and absf(_gh(pb) - _gh(pa)) / seg > 0.06:
					return true
			"aula_stop":
				for sp in stops:
					if Vector2(float(sp["pos"][0]), float(sp["pos"][1])).distance_to(pb) < 18.0:
						return true
			"aula_faixas":
				if int(edge_lanes.get(e, 1)) >= 2:
					n_lanes += 1
					if n_lanes >= 3:
						return true
			"aula_prioridade":
				if adj[b].size() >= 3 and not edge_round.get(e, false) and str(edge_hw.get(e, "")) in ["residential", "living_street", "unclassified", "service"]:
					var ruled := false
					for sg in signals:
						if Vector2(float(sg[0]), float(sg[1])).distance_to(pb) < 25.0:
							ruled = true
							break
					if not ruled:
						return true
	return false


## Fim da aula: 1 a 3 estrelas (guardadas) e as faltas que houve.
func _finish_lesson(faults: int, crashes: int) -> void:
	var stars := 1
	if crashes == 0 and faults <= 10:
		stars = 2
	if crashes == 0 and faults == 0 and speeding_time < 2.0:
		stars = 3
	var prog := load_progress()
	var best := maxi(int(prog.get(route_mode, 0)), stars)
	prog[route_mode] = best
	save_progress(prog)
	var t := "AULA CONCLUÍDA\n%s\n\n%d de 3 estrelas  (melhor: %d)\n" % [str(LESSONS[route_mode][0]), stars, best]
	t += _fault_list()
	if stars < 3:
		t += "\nPara 3 estrelas: sem faltas, sem batidas e sem excesso de velocidade."
	t += "\n\nNova aula do mesmo tipo daqui a pouco (P para outra já)."
	report_label.text = t
	report_time = 10.0
	_say("Aula concluída com %d estrelas." % stars)


## Fim do exame: relatorio como o do examinador (aprovado / reprovado e as faltas).
func _exam_report(crashes: int) -> void:
	var fl: Array = car.get("faults_log")
	var total := 0
	var eliminatory := ""
	for i in range(faults_at_start, fl.size()):
		var f: Dictionary = fl[i]
		total += int(f["pts"])
		var m := str(f["msg"]).to_lower()
		for w in ["vermelho", "stop", "sentido proibido", "atropel", "muito grave"]:
			if m.contains(w) and eliminatory == "":
				eliminatory = str(f["msg"])
	if crashes > 0 and eliminatory == "":
		eliminatory = "Provocou um acidente."
	var passed := eliminatory == "" and total <= 30
	var t := "RELATÓRIO DO EXAME\n\n"
	t += ("APROVADO! Parabéns!" if passed else "REPROVADO") + "\n"
	if eliminatory != "":
		t += "Falta eliminatória: " + eliminatory + "\n"
	elif not passed:
		t += "Demasiadas faltas leves (%d pontos; o máximo é 30).\n" % total
	t += "\n" + _fault_list()
	t += "\nAs faltas estão marcadas a vermelho no mapa (J)."
	report_label.text = t
	report_time = 25.0
	_say("Aprovado. Parabéns!" if passed else "Reprovado. Veja o relatório.")
	var prog := load_progress()
	prog["exames"] = int(prog.get("exames", 0)) + 1
	if passed:
		prog["aprovado"] = int(prog.get("aprovado", 0)) + 1
	save_progress(prog)


func _fault_list() -> String:
	var fl: Array = car.get("faults_log")
	if fl.size() <= faults_at_start:
		return "Sem faltas!"
	var counts: Dictionary = {}
	for i in range(faults_at_start, fl.size()):
		var m := str(fl[i]["msg"])
		counts[m] = int(counts.get(m, 0)) + 1
	var t := "Faltas:\n"
	for m in counts.keys():
		t += "- " + str(m) + (" (x%d)" % int(counts[m]) if int(counts[m]) > 1 else "") + "\n"
	return t


static func load_progress() -> Dictionary:
	if not FileAccess.file_exists("user://progresso.json"):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string("user://progresso.json"))
	return d if d is Dictionary else {}


static func save_progress(d: Dictionary) -> void:
	var f := FileAccess.open("user://progresso.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))


## ZONAS ARMADILHA: os sitios do percurso onde se chumba no exame em Lisboa por nao se
## conhecer a cidade. Descobertas a partir dos dados reais do mapa; o instrutor da a dica
## uns 80 m antes (texto + voz) e aparecem a laranja no mapa.
func _find_traps(path: PackedInt64Array) -> void:
	traps.clear()
	var stops: Array = map_data.get("stops", [])
	var signals: Array = map_data.get("signals", [])
	var in_round := false
	var prev_lim := -1.0
	for j in range(path.size() - 1):
		var a := int(path[j])
		var b := int(path[j + 1])
		var e := Vector2i(a, b)
		var pa: Vector2 = id_to_pos[a]
		var pb: Vector2 = id_to_pos[b]
		var seg := pa.distance_to(pb)
		var hw := str(edge_hw.get(e, ""))
		# rotunda grande (2+ faixas): a escolha de faixa e o que mais se falha
		var is_r: bool = edge_round.get(e, false)
		if is_r and not in_round:
			if int(edge_lanes.get(e, 1)) >= 2:
				_add_trap(pa, "Rotunda com várias faixas: para sair na 1.ª ou 2.ª saída fique na faixa da direita; para sair mais à frente use a interior e passe para a direita antes de sair, sempre com pisca.")
		in_round = is_r
		# carris do eletrico
		if edge_tram.get(e, false):
			_add_trap(pa, "Carris do elétrico: não pare em cima deles e cuidado com a aderência (com chuva escorregam). O elétrico não se desvia de ninguém.")
		# subidas e descidas a serio (Lisboa e cheia delas)
		if seg > 15.0:
			var grade := (_gh(pb) - _gh(pa)) / seg
			if grade > 0.07:
				_add_trap(pa, "Subida íngreme: se tiver de parar aqui, puxe o travão de mão (Espaço) e arranque sem descair. É um clássico do exame.")
			elif grade < -0.07:
				_add_trap(pa, "Descida acentuada: use uma mudança baixa (travão-motor) e não vá só com o travão. Cuidado com quem atravessa em baixo.")
		# paralelepipedos
		if str(edge_surface.get(e, "asphalt")) == "sett":
			_add_trap(pa, "Piso em paralelepípedo (calçada): tem menos aderência, trave mais cedo e com suavidade.")
		# entra numa zona 30
		var lim: float = float(edge_limit.get(e, 50.0))
		if prev_lim > 0.0 and lim < prev_lim - 5.0:
			_add_trap(pa, "Atenção: o limite baixa para %d km/h. Os examinadores reparam muito nas mudanças de limite." % int(lim))
		prev_lim = lim
		# entrada numa via rapida
		if hw in ["trunk_link", "motorway_link"]:
			var nxt := str(edge_hw.get(Vector2i(b, int(path[mini(j + 2, path.size() - 1)])), ""))
			if nxt in ["trunk", "motorway"]:
				_add_trap(pb, "Entrada em via rápida: use a via de aceleração para ganhar velocidade, olhe pelo espelho e ceda a quem já lá circula.")
		# STOP e cedencia perto do cruzamento seguinte
		for sp in stops:
			var spos := Vector2(float(sp["pos"][0]), float(sp["pos"][1]))
			if spos.distance_to(pb) < 18.0:
				if str(sp.get("kind", "")) == "stop":
					_add_trap(pb, "STOP: pare completamente (rodas paradas) antes da linha, mesmo sem ninguém a vir. Não parar é reprovação.")
				else:
					_add_trap(pb, "Sinal de cedência: abrande e ceda a passagem a quem vem na outra via.")
				break
		# cruzamento sem semaforos nem sinais, numa rua calma: prioridade a direita
		if adj[b].size() >= 3 and not edge_round.get(e, false) and hw in ["residential", "living_street", "unclassified", "service"]:
			var ruled := false
			for sg in signals:
				if Vector2(float(sg[0]), float(sg[1])).distance_to(pb) < 25.0:
					ruled = true
					break
			if not ruled:
				for sp2 in stops:
					if Vector2(float(sp2["pos"][0]), float(sp2["pos"][1])).distance_to(pb) < 25.0:
						ruled = true
						break
			if not ruled:
				_add_trap(pb, "Cruzamento sem sinais: quem vem da sua DIREITA tem prioridade. Muita gente chumba aqui.")
	# armadilhas escritas a mao (ficheiro res://armadilhas.json, se existir):
	# [{"pos": [x, z], "texto": "..."}]
	if FileAccess.file_exists("res://armadilhas.json"):
		var extra = JSON.parse_string(FileAccess.get_file_as_string("res://armadilhas.json"))
		if extra is Array:
			for t in extra:
				if t is Dictionary and t.has("pos"):
					var tp := Vector2(float(t["pos"][0]), float(t["pos"][1]))
					if _dist_to_route(tp) < 30.0:
						_add_trap(tp, str(t.get("texto", "")))
	print("Zonas armadilha neste percurso: ", traps.size())


func _add_trap(pos: Vector2, text: String) -> void:
	# no maximo uma dica a cada 120 m (para nao encher o ecra) e nunca a mesma dica seguida
	for t in traps:
		var tp: Vector2 = t["pos"]
		if tp.distance_to(pos) < 120.0:
			return
	if not traps.is_empty() and str(traps[traps.size() - 1]["text"]) == text:
		var last: Vector2 = traps[traps.size() - 1]["pos"]
		if last.distance_to(pos) < 400.0:
			return
	traps.append({"pos": pos, "text": text, "said": false})


## Altura do terreno (colinas) num ponto; 0 se o mapa for plano.
func _gh(p: Vector2) -> float:
	if terrain != null and bool(terrain.get("ok")):
		return float(terrain.h2(p))
	return 0.0


func _draw_route(path: PackedInt64Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := road_height + 0.15
	var half := 1.6
	for i in range(path.size() - 1):
		var a: Vector2 = id_to_pos[int(path[i])]
		var b: Vector2 = id_to_pos[int(path[i + 1])]
		var dir := b - a
		if dir.length() < 0.01:
			continue
		var n := Vector2(-dir.y, dir.x).normalized() * half
		var parts := maxi(1, int(ceil(dir.length() / 8.0)))
		for k in range(parts):
			var qa := a.lerp(b, float(k) / float(parts))
			var qb := a.lerp(b, float(k + 1) / float(parts))
			var p1 := Vector3(qa.x + n.x, y + _gh(qa + n), qa.y + n.y)
			var p2 := Vector3(qa.x - n.x, y + _gh(qa - n), qa.y - n.y)
			var p3 := Vector3(qb.x - n.x, y + _gh(qb - n), qb.y - n.y)
			var p4 := Vector3(qb.x + n.x, y + _gh(qb + n), qb.y + n.y)
			for v in [p1, p2, p3, p1, p3, p4]:
				st.add_vertex(v)
	st.generate_normals()
	route_mesh = MeshInstance3D.new()
	route_mesh.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.85, 0.1)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	route_mesh.material_override = m
	route_mesh.visible = show_route_line
	world.add_child(route_mesh)


func _make_marker(pos: Vector2) -> void:
	marker = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.5
	cyl.bottom_radius = 2.5
	cyl.height = 60.0
	marker.mesh = cyl
	marker.position = Vector3(pos.x, 30.0 + _gh(pos), pos.y)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.85, 0.1, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = m
	marker.visible = show_route_line
	world.add_child(marker)


func _dist_to_route(p: Vector2) -> float:
	var best := INF
	for i in range(route_pts.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(p, route_pts[i], route_pts[i + 1])
		best = minf(best, p.distance_to(q))
	return best


func _reset_car() -> void:
	if route_pts.size() < 2:
		return
	var p := Vector2(car.position.x, car.position.z)
	var best_d := INF
	var best_q := p
	var best_dir := Vector2(0.0, -1.0)
	for i in range(route_pts.size() - 1):
		var a := route_pts[i]
		var b := route_pts[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_to(q)
		if d < best_d and a.distance_to(b) > 0.01:
			best_d = d
			best_q = q
			best_dir = (b - a).normalized()
	car.call("place_at", Vector3(best_q.x, road_height + _gh(best_q), best_q.y), atan2(-best_dir.x, -best_dir.y))


# ---------------------------------------------------------------- jogo

## Limite de velocidade da rua onde estas, multas por excesso de velocidade
## e por circular em sentido proibido (como no Codigo da Estrada).
func _check_road_rules(delta: float, cp: Vector2, kmh: float) -> void:
	fine_cooldown = maxf(0.0, fine_cooldown - delta)
	limit_timer -= delta
	var e := Vector2i(-1, -1)
	if limit_timer <= 0.0:
		limit_timer = 0.25
		e = nearest_edge(cp)
		if e.x != -1:
			cur_limit = float(edge_limit.get(e, 50.0))
			cur_surface = str(edge_surface.get(e, "asphalt"))
			var nm_now := str(edge_name.get(e, edge_name.get(Vector2i(e.y, e.x), "")))
			if nm_now != "":
				cur_street = nm_now
			# Sentido proibido: a rua so tem o sentido b -> a e vais de a para b?
			var yaw: float = car.rotation.y
			var fwd := Vector2(-sin(yaw), -cos(yaw)) * signf(float(car.get("speed")))
			var d := (id_to_pos[e.y] - id_to_pos[e.x]).normalized()
			var legal_ab: bool = out[e.x].has(e.y)
			var legal_ba: bool = out[e.y].has(e.x)
			var going_ab := fwd.dot(d) > 0.6
			var going_ba := fwd.dot(d) < -0.6
			if kmh > 6.0 and ((going_ab and not legal_ab) or (going_ba and not legal_ba)):
				wrong_time += 0.25
			else:
				wrong_time = 0.0
	if wrong_time > 1.5 and fine_cooldown <= 0.0:
		car.call("fine", "Circulação em sentido proibido!", 250, 30)
		fine_cooldown = 12.0
		wrong_time = 0.0
	# Excesso de velocidade (dentro da localidade)
	var excess := kmh - cur_limit
	if excess > 8.0:
		over_time += delta
	else:
		over_time = 0.0
	if over_time > 2.5 and fine_cooldown <= 0.0:
		if excess > 40.0:
			car.call("fine", "Excesso de velocidade muito grave (%d km/h em zona de %d)!" % [int(kmh), int(cur_limit)], 500, 40)
		elif excess > 20.0:
			car.call("fine", "Excesso de velocidade grave (%d km/h em zona de %d)!" % [int(kmh), int(cur_limit)], 120, 20)
		else:
			car.call("fine", "Excesso de velocidade (%d km/h em zona de %d)." % [int(kmh), int(cur_limit)], 60, 10)
		fine_cooldown = 15.0
		over_time = 0.0


func _process(delta: float) -> void:
	if car == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var kmh := absf(float(car.get("speed"))) * 3.6
	var cp := Vector2(car.position.x, car.position.z)
	_check_road_rules(delta, cp, kmh)
	var limit := cur_limit
	var over := kmh > limit + 3.0
	speed_label.text = "%d km/h  (limite %d)%s" % [int(kmh), int(limit), ("    |  " + cur_street) if cur_street != "" else ""]
	speed_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3) if over else Color(1.0, 1.0, 1.0))
	speed_label.position = Vector2(24.0, vp.y - 84.0)
	help_label.position = Vector2(24.0, vp.y - 34.0)
	score_label.text = "Pontos: %d    Multas: %d €" % [score, int(car.get("fines_eur"))]
	score_label.position = Vector2(vp.x / 2.0 - 150.0, 14.0)
	if bool(minimap.get("big")):
		minimap.size = Vector2(vp.x * 0.8, vp.y * 0.8)
		minimap.position = vp * 0.1
	else:
		minimap.size = Vector2(230.0, 230.0)
		minimap.position = Vector2(vp.x - 254.0, 18.0)
	map_t -= delta
	if map_t <= 0.0:
		map_t = 0.125   # 8 vezes por segundo chega (poupa muito o processador)
		minimap.queue_redraw()
	if report_time > 0.0:
		report_time -= delta
		report_label.visible = true
		report_label.size = Vector2(minf(vp.x * 0.7, 820.0), 0.0)
		report_label.position = Vector2((vp.x - report_label.size.x) / 2.0, vp.y * 0.18)
	else:
		report_label.visible = false
	# faltas novas: marca-as no mapa
	var fl: Array = car.get("faults_log")
	while fault_marks.size() < fl.size() - faults_at_start:
		fault_marks.append(fl[faults_at_start + fault_marks.size()]["pos"])
	var j_down := Input.is_physical_key_pressed(KEY_J)
	if j_down and not j_was_down:
		minimap.set("big", not bool(minimap.get("big")))
	j_was_down = j_down
	var l_down := Input.is_physical_key_pressed(KEY_L)
	if l_down and not l_was_down:
		show_route_line = not show_route_line
		if route_mesh != null:
			route_mesh.visible = show_route_line
		if marker != null:
			marker.visible = show_route_line
	l_was_down = l_down

	var r_down := Input.is_physical_key_pressed(KEY_P)
	if r_down and not r_was_down:
		_new_route()
	r_was_down = r_down
	var t_down := Input.is_physical_key_pressed(KEY_T)
	if t_down and not t_was_down:
		_reset_car()
	t_was_down = t_down

	if arrived_timer > 0.0:
		arrived_timer -= delta
		if arrived_timer <= 0.0:
			_new_route()
		return
	if step_i >= steps.size():
		return
	route_time += delta
	if over:
		speeding_time += delta

	var p := Vector2(car.position.x, car.position.z)

	# Perdeste-te? Recalcula o percurso a partir de onde estas.
	if _dist_to_route(p) > 45.0:
		off_route_time += delta
		if off_route_time > 3.0:
			_say("A recalcular o percurso.")
			_new_route()
			return
	else:
		off_route_time = 0.0

	# dicas das zonas armadilha (uns 80 m antes)
	for t in traps:
		if not bool(t["said"]) and p.distance_to(t["pos"]) < 80.0:
			t["said"] = true
			car.call("warn", "DICA DE LISBOA: " + str(t["text"]), 0)
			car.set("warn_time", 9.0)
			_say(str(t["text"]))
			break

	var st: Dictionary = steps[step_i]
	var pos: Vector2 = st["pos"]
	var is_last: bool = st["last"]
	var text: String = st["text"]
	var d := p.distance_to(pos)

	var shown := int(d)
	if d > 50.0:
		shown = int(round(d / 10.0)) * 10
	info_label.text = _cap(text) + "\nem " + str(shown) + " m"
	if dest_name != "":
		info_label.text += "\nDestino: " + dest_name

	if not is_last and not said_far and d < 160.0:
		said_far = true
		_say("Daqui a %d metros, %s" % [int(round(d / 10.0)) * 10, text])
	# Pisca: lembra a tempo e tira pontos se fizer a curva sem ele.
	var need: int = int(st.get("blink", _blink_needed(text)))
	var want_lane: int = int(st.get("lane", 0))
	if not is_last and want_lane != 0 and not lane_warned and d < 22.0 and not _in_lane(p, want_lane):
		lane_warned = true
		car.call("warn", "Devia estar na faixa da " + ("esquerda" if want_lane == -1 else "direita") + " para esta manobra!", 5)
	if bool(st.get("round", false)) and not round_tip and d < 70.0:
		round_tip = true
		var g: int = int(car.get("gear"))
		var tip := "Rotunda: abrande, ceda a passagem a quem já circula nela"
		if bool(car.get("manual")) and g > 2:
			tip += " e reduza para 2.ª"
		car.call("warn", tip + ".", 0)
	if need != 0 and d < 60.0 and int(car.get("blinker")) == need:
		blink_ok = true
	if not is_last and need != 0 and not said_blink and d < 55.0 and int(car.get("blinker")) != need:
		said_blink = true
		car.call("warn", "Ligue o pisca para a " + ("esquerda (Z)" if need == -1 else "direita (X)") + ".", 0)
	if not is_last and not said_near and d < 35.0:
		said_near = true
		_say("Agora, " + text)

	if d < 14.0:
		if is_last:
			var secs := int(route_time)
			var crashes := int(car.get("crashes")) - crashes_at_start
			var par := route_len / 9.0
			var time_bonus := clampi(int((par - route_time) * 2.0), 0, 100)
			var faults := int(car.get("penalty")) - penalty_at_start
			var pts := maxi(0, 100 + time_bonus - crashes * 20 - int(speeding_time) * 3 - faults)
			score += pts
			info_label.text = "Chegou ao destino!\nTempo %d:%02d   Batidas %d   Infrações -%d\n+%d pontos" % [floori(secs / 60.0), secs % 60, crashes, faults, pts]
			_say("Chegou ao seu destino.")
			arrived_timer = 7.0
			if route_mode.begins_with("aula_"):
				_finish_lesson(faults, crashes)
				arrived_timer = 10.0
			elif route_mode == "exame":
				_exam_report(crashes)
				arrived_timer = 25.0
		else:
			if need != 0 and not blink_ok and int(car.get("blinker")) != need:
				car.call("warn", "Fez a manobra sem pisca!", 10)
			step_i += 1
			said_far = false
			said_near = false
			said_blink = false
			lane_warned = false
			round_tip = false
			blink_ok = false
