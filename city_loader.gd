extends Node3D
## Constroi a cidade a partir do JSON gerado pelo tools/osm_to_json.py (dados reais do
## OpenStreetMap) e cria o carro, o instrutor, o transito, os eletricos e o gestor de graficos.
##
## Para ser leve numa placa grafica fraca, a cidade e dividida em BLOCOS de 160 m:
## cada bloco so e desenhado quando esta perto (o nevoeiro esconde o corte) e as coisas
## rasas (estrada, passeios) nao fazem sombra. A qualidade ajusta-se sozinha (tecla F).
##
## Dados (c) OpenStreetMap contributors (ODbL): mantem a atribuicao.

@export var json_path: String = "res://lisboa.json"
@export var road_height: float = 0.3
const SIDEWALK := 0.15   # altura do passeio acima da estrada (lancil de 15 cm)
var jgrid: Dictionary = {}   # cruzamentos numa grelha de 20 m (para walk_y)
var t0: int = 0               # para escrever na Saida quanto tempo demora cada passo
var water_grid: Dictionary = {}  # grelha de 50 m -> triangulos de agua (rio)
var road_grid: Dictionary = {}   # grelha de 20 m -> [a, b, meia-largura] de cada troco de rua
@export var show_ground: bool = true
## true = conduzes um carro (W A S D ou setas); false = camara livre
@export var drive_mode: bool = true
## arvores ao longo das ruas
@export var trees: bool = true
## candeeiros, pilaretes, placas com os nomes das ruas e sinais de transito
@export var street_furniture: bool = true
## eletricos amarelos a circular nas linhas reais
@export var trams: bool = true

const CHUNK: float = 160.0

const TerrainScript := preload("res://terrain.gd")
const CarMesh := preload("res://car_mesh.gd")
var ter = TerrainScript.new()      # alturas reais (colinas); sem dados, tudo plano
var sun: DirectionalLight3D
var env: Environment
var player: Node3D
var guide: Node

# Blocos: "camada|bx|bz" -> SurfaceTool. Cada camada tem um material.
var layers: Dictionary = {}
var layer_mats: Dictionary = {}
var bollard_spots: Array[Transform3D] = []
var obj: Node = null                 # objetos reais da pasta res://objetos (objetos.gd)
var crossing_spots: Array = []       # [centro, direcao da rua, normal, meia-largura] de cada passadeira
var shop_fronts: Array = []          # [ponto na fachada, para fora, ao longo, categoria]

const ASPHALT_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_tex = false;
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
	float closeby = 1.0 - smoothstep(10.0, 45.0, dist);
	float x = abs(UV.x);   // 0 = meio da rua, 1 = berma
	float n = vnoise(wpos.xz * 0.3) * 0.6 + vnoise(wpos.xz * 5.0) * 0.4 * closeby;
	vec3 c = vec3(0.17, 0.17, 0.18) + (n - 0.5) * 0.07;
	float rough = 0.88;
	if (has_tex) {
		// textura fotografica (Poly Haven), em metros, com variacao larga para nao se ver a repeticao
		vec2 tuv = UV2 / 4.0;
		c = texture(tex_albedo, tuv).rgb * (0.8 + 0.35 * vnoise(wpos.xz * 0.04));
		NORMAL_MAP = texture(tex_normal, tuv).rgb;
		rough = texture(tex_rough, tuv).r;
	}
	// remendos de alcatrao novo
	float patchy = smoothstep(0.73, 0.77, vnoise(wpos.xz * 0.06 + 13.0));
	c = mix(c, vec3(0.10, 0.10, 0.11), patchy * 0.75);
	// marcas dos pneus (mais escuras e polidas)
	float tracks = smoothstep(0.13, 0.0, abs(x - 0.28)) + smoothstep(0.13, 0.0, abs(x - 0.72));
	c *= 1.0 - 0.13 * tracks;
	// valeta junto ao lancil (mais escura, com sujidade)
	c *= 1.0 - 0.3 * smoothstep(0.86, 1.0, x);
	// fissuras finas
	float crack = 1.0 - smoothstep(0.0, 0.025, abs(vnoise(wpos.xz * 0.9 + 4.0) - 0.5));
	if (!has_tex) {
		c *= 1.0 - 0.35 * crack * closeby;
	}
	ALBEDO = c;
	ROUGHNESS = rough - 0.18 * tracks;
	SPECULAR = 0.35;
}
"""

# Paralelepipedos de granito (muitas ruas antigas de Lisboa).
const SETT_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_tex = false;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float closeby = 1.0 - smoothstep(10.0, 40.0, dist);
	if (has_tex) {
		vec2 tuv = UV2 / 2.0;
		vec3 tc = texture(tex_albedo, tuv).rgb * (0.85 + 0.3 * hash(floor(wpos.xz * 0.1)));
		tc *= 1.0 - 0.25 * smoothstep(0.86, 1.0, abs(UV.x));
		ALBEDO = tc;
		NORMAL_MAP = texture(tex_normal, tuv).rgb;
		ROUGHNESS = 0.75;
	} else {
	vec2 p = vec2(UV.y * 9.0, UV.x * 20.0);   // pedras alinhadas com a rua
	p.x += step(1.0, mod(floor(p.y), 2.0)) * 0.5;
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float gap = (1.0 - smoothstep(0.04, 0.14, edge)) * closeby;
	float bulge = 1.0 - pow(max(abs(f.x - 0.5), abs(f.y - 0.5)) * 2.0, 3.0);
	vec3 c = vec3(0.37, 0.36, 0.35) * (0.82 + 0.3 * hash(cell) * closeby) * (0.9 + 0.1 * bulge * closeby);
	c = mix(c, vec3(0.13, 0.13, 0.13), gap * 0.75);
	float x = abs(UV.x);
	c *= 1.0 - 0.25 * smoothstep(0.86, 1.0, x);
	ALBEDO = c;
	ROUGHNESS = 0.55 + 0.35 * gap;
	}
}
"""

# Agua do Tejo: ondas leves, mais clara ao longe (reflexo do ceu).
const WATER_SHADER := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float t = TIME * 0.6;
	vec2 p = wpos.xz;
	float w = sin(p.x * 0.35 + t) * 0.5 + sin(p.y * 0.27 - t * 1.3) * 0.5 + sin((p.x + p.y) * 0.9 + t * 2.0) * 0.25;
	vec3 view = normalize(CAMERA_POSITION_WORLD - wpos);
	float fres = pow(1.0 - clamp(view.y, 0.0, 1.0), 3.0);
	vec3 deep = vec3(0.10, 0.24, 0.30);
	vec3 sky = vec3(0.62, 0.74, 0.86);
	ALBEDO = mix(deep, sky, fres * 0.8) + w * 0.015;
	NORMAL_MAP = vec3(0.5 + w * 0.05, 0.5 - w * 0.05, 1.0);
	ROUGHNESS = 0.08;
	METALLIC = 0.3;
}
"""

# Calcada portuguesa: pedrinhas brancas com ondas pretas (como no Rossio).
const GRASS_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;
uniform vec3 tint = vec3(1.0);
uniform float scale = 0.25;
varying vec3 wpos;
varying vec3 wn;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 uv = wpos.xz * scale;
	// manchas grandes (relva mais seca / mais verde) para nao se ver a repeticao
	float big = vnoise(wpos.xz * 0.02) * 0.6 + vnoise(wpos.xz * 0.07) * 0.4;
	vec3 c = vec3(0.30, 0.42, 0.22);
	vec3 n = wn;
	if (has_tex) {
		c = texture(tex_albedo, uv).rgb;
		c = mix(c, texture(tex_albedo, uv * 0.37 + 0.5).rgb, 0.4);
		vec3 tn = texture(tex_normal, uv).rgb * 2.0 - 1.0;
		n = normalize(wn + vec3(tn.x, 0.0, -tn.y) * 0.8);
	}
	c *= mix(vec3(1.05, 0.95, 0.75), vec3(0.85, 1.05, 0.85), big);
	ALBEDO = c * tint;
	if (n.y < 0.0) { n = -n; }   // o chao e sempre visto de cima
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.95;
}
"""


const CALCADA_SHADER := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_rough : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_tex = false;
uniform bool has_albedo = false;
uniform float nscale = 0.7;
void fragment() {
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float close = 1.0 - smoothstep(8.0, 30.0, dist);
	if (has_tex) {
		// pedras com relevo (umas mais altas do que outras), visto de perto
		vec3 tn = texture(tex_normal, wpos.xz * nscale).rgb * 2.0 - 1.0;
		vec3 wnn = normalize(vec3(tn.x * close, 1.0, -tn.y * close));
		NORMAL = normalize((VIEW_MATRIX * vec4(wnn, 0.0)).xyz);
	}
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
	// calcada desenhada por codigo (tools/texturas_codigo.py): pedras irregulares de calcario
	if (has_albedo) {
		c = texture(tex_albedo, wpos.xz * nscale).rgb;
	}
	ALBEDO = c;
	ROUGHNESS = has_tex ? clamp(texture(tex_rough, wpos.xz * 0.7).r * 1.1, 0.4, 1.0) : 0.9;
}
"""


var map_cache: Dictionary = {}
var map_lat: float = 38.75   # latitude do mapa (Baixa < 38.73: fachadas pombalinas)


## Primeiro aparece o menu (mapa, partida, percurso). A cidade so e construida depois.
func _ready() -> void:
	var maps: Array = []
	var known: Array = [["res://exame_chelas.json", "Zona do exame - Chelas (recomendado: mais leve e com mais vida)"],
		["res://chelas.json", "Chelas / Olivais / Marvila (mapa grande)"], ["res://lisboa.json", "Baixa / Chiado / Rossio / Cais do Sodré"]]
	for m in known:
		if FileAccess.file_exists(str(m[0])):
			maps.append({"path": m[0], "name": m[1]})
	if maps.is_empty() and FileAccess.file_exists(json_path):
		maps.append({"path": json_path, "name": json_path.get_file()})
	if maps.is_empty():
		push_error("Nao encontrei nenhum mapa (.json) na pasta do projeto.")
		return
	var menu := CanvasLayer.new()
	menu.set_script(load("res://menu.gd"))
	add_child(menu)
	menu.call("setup", self, maps)


## Le um mapa (e guarda-o para nao ler duas vezes).
func load_map(path: String) -> Dictionary:
	if not map_cache.has(path):
		map_cache[path] = _load_json(path)
	return map_cache[path]


## Constroi a cidade e comeca o jogo com as escolhas do menu.
func start_game(data: Dictionary, choice: Dictionary) -> void:
	if data.is_empty():
		return
	t0 = Time.get_ticks_msec()
	var org = data.get("origin", {})
	if org is Dictionary:
		map_lat = float((org as Dictionary).get("lat", 38.75))
	Engine.set_meta("estilo_anime", str(choice.get("style", "realista")) == "anime")
	print("Estilo grafico: ", "Anime (cel-shading)" if CarMesh.toon_on() else "Realista")
	obj = Node3D.new()
	obj.set_script(load("res://objetos.gd"))
	add_child(obj)
	obj.call("load_models")
	if ter.load_from(data.get("terrain", {})):
		print("Relevo real: sim (", data["terrain"]["min"], " a ", data["terrain"]["max"], " m)")
	else:
		print("Relevo real: nao (mapa plano)")
	_setup_layer_materials()
	if show_ground:
		_add_ground(data["bounds"])
	_add_water(data.get("water", []))
	_add_areas(data.get("areas", []))
	_add_paths(data.get("paths", []))
	_add_roads(data["roads"], data.get("crossings", []))
	_tick("ruas")
	if street_furniture:
		_add_parked_cars(data["roads"])
	_add_trams_rails(data.get("trams", []))
	_add_buildings(data["buildings"])
	_tick("edificios")
	_commit_layers()
	_tick("blocos")
	_add_monuments(data.get("monuments", []))
	if street_furniture:
		_add_shop_signs(data.get("shops", []), data["buildings"])
	if trees:
		var real_trees: Array = data.get("trees", [])
		if real_trees.size() >= 50:
			_add_tree_meshes(real_trees)
		else:
			_add_trees(data["roads"], data["buildings"])
	if street_furniture:
		_add_lamps(data["roads"], data["buildings"])
		_add_bollards()
		var signs := Node3D.new()
		signs.set_script(load("res://street_signs.gd"))
		add_child(signs)
		signs.set("ter", ter)
		signs.set("crossings", crossing_spots)
		signs.set("loader", self)
		signs.call("build", data["roads"], road_height)
	_add_light_and_environment()
	_tick("sinais e ceu")
	if drive_mode:
		_spawn_car(data, choice)
		_tick("carro, instrutor e transito")
		if trams and player != null:
			var tram_node := Node3D.new()
			tram_node.set_script(load("res://trams.gd"))
			add_child(tram_node)
			tram_node.set("ter", ter)
			tram_node.call("setup", data.get("trams", []), road_height, player)
			if guide != null:
				guide.set("trams", tram_node)
		if player != null and guide != null:
			var people := Node3D.new()
			people.set_script(load("res://pessoas.gd"))
			add_child(people)
			people.call("setup", guide, player)
	else:
		_add_fly_camera()
	_place_objects(data)
	_add_street_life(data)
	_tick("objetos")
	var q := Node.new()
	q.set_script(load("res://quality.gd"))
	add_child(q)
	q.call("setup", sun, env, player)
	print("Cidade criada: ", data["roads"].size(), " ruas, ", data["buildings"].size(), " edificios.")


## Escreve na Saida quanto tempo ja passou (para saber que passo demora mais).
func _tick(what: String) -> void:
	print("  [", what, ": ", snappedf(float(Time.get_ticks_msec() - t0) / 1000.0, 0.1), " s]")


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
	CarMesh.style_material(m)
	return m


## Luz em degraus (cel-shading) para os shaders da cidade no estilo Anime: a parte ao sol fica
## de uma cor so, a parte na sombra de outra, com uma passagem rapida - como no Genshin/Zelda.
const TOON_LIGHT := """
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, 0.08, ndl) * smoothstep(0.35, 0.55, ATTENUATION);
	DIFFUSE_LIGHT += mix(0.42, 1.0, lit) * LIGHT_COLOR / 2.0;
	float sp = smoothstep(0.93, 0.95, dot(reflect(-LIGHT, NORMAL), VIEW)) * lit;
	SPECULAR_LIGHT += sp * 0.15 * LIGHT_COLOR / 2.0;
}
"""


func _shader_mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	if CarMesh.toon_on() and not code.contains("void light()") and code.contains("spatial"):
		code += TOON_LIGHT
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


# ================================================================ blocos (camadas)

func _setup_layer_materials() -> void:
	layer_mats["asphalt"] = _shader_mat(ASPHALT_SHADER)
	layer_mats["sett"] = _shader_mat(SETT_SHADER)
	layer_mats["calcada"] = _shader_mat(CALCADA_SHADER)
	var marks := _make_material(Color(0.86, 0.86, 0.82))
	marks.roughness = 0.6
	layer_mats["marks"] = marks
	var curb := _make_material(Color(0.66, 0.65, 0.62))
	curb.roughness = 0.8
	layer_mats["curb"] = curb
	var rails := _make_material(Color(0.55, 0.55, 0.58))
	rails.metallic = 0.9
	rails.roughness = 0.25
	layer_mats["rails"] = rails
	var park := _shader_mat(GRASS_SHADER)
	layer_mats["park"] = park
	layer_mats["buildings"] = _make_building_material()
	# chao fora das ruas: relva mais seca e acastanhada (terrenos de Lisboa), nada de cinzento vazio
	var ground := _shader_mat(GRASS_SHADER)
	ground.set_shader_parameter("tint", Vector3(0.95, 0.88, 0.70))
	ground.set_shader_parameter("scale", 0.18)
	layer_mats["ground"] = ground
	# Texturas fotograficas (pasta res://texturas, do Poly Haven). Sem a pasta, usa os desenhos por codigo.
	var asf := _tex("asfalto_cor.jpg")
	if asf != null:
		var m: ShaderMaterial = layer_mats["asphalt"]
		m.set_shader_parameter("tex_albedo", asf)
		m.set_shader_parameter("tex_normal", _tex("asfalto_normal.jpg"))
		m.set_shader_parameter("tex_rough", _tex("asfalto_rugosidade.jpg"))
		m.set_shader_parameter("has_tex", true)
	var par := _tex("paralelos_cor.jpg")
	if par != null:
		var m2: ShaderMaterial = layer_mats["sett"]
		m2.set_shader_parameter("tex_albedo", par)
		m2.set_shader_parameter("tex_normal", _tex("paralelos_normal.jpg"))
		m2.set_shader_parameter("has_tex", true)
	var reb := _tex("reboco_cor.jpg")
	var tel := _tex("telhas_cor.jpg")
	if reb != null and tel != null:
		var m3: ShaderMaterial = layer_mats["buildings"]
		m3.set_shader_parameter("tex_plaster", reb)
		m3.set_shader_parameter("tex_roof", tel)
		m3.set_shader_parameter("has_tex", true)
	var rv := _tex("relva_cor.jpg")
	if rv != null:
		for lname in ["park", "ground"]:
			var gm: ShaderMaterial = layer_mats[lname]
			gm.set_shader_parameter("tex_albedo", rv)
			gm.set_shader_parameter("tex_normal", _tex("relva_normal.jpg"))
			gm.set_shader_parameter("has_tex", true)
	var cn := _tex("calcada_normal.jpg")
	if cn != null:
		var cm: ShaderMaterial = layer_mats["calcada"]
		cm.set_shader_parameter("tex_normal", cn)
		cm.set_shader_parameter("tex_rough", _tex("calcada_rugosidade.jpg"))
		cm.set_shader_parameter("has_tex", true)
	# calcada desenhada por codigo: cor + relevo que condizem (pedras irregulares, ~5 cm)
	var ccor := _tex("calcada_cor.jpg")
	if ccor != null:
		var cm2: ShaderMaterial = layer_mats["calcada"]
		cm2.set_shader_parameter("tex_albedo", ccor)
		cm2.set_shader_parameter("has_albedo", true)
		cm2.set_shader_parameter("nscale", 0.65)
		var crel := _tex("calcada_relevo.jpg")
		if crel != null:
			cm2.set_shader_parameter("tex_normal", crel)
			cm2.set_shader_parameter("has_tex", true)
	# fachada fotografica conforme a zona: Baixa (mais a sul) = pombalina; Chelas/Olivais = anos 70
	var lat := map_lat
	var fph := _tex("fachada_pombalina.jpg") if lat < 38.73 else _tex("fachada_anos70.jpg")
	if fph != null:
		var bmf: ShaderMaterial = layer_mats["buildings"]
		bmf.set_shader_parameter("fac_photo", fph)
		bmf.set_shader_parameter("has_fphoto", true)
		bmf.set_shader_parameter("fphoto_size", Vector2(6.6, 4.2) if lat < 38.73 else Vector2(7.0, 6.4))
	var fz := _tex("fachada_azulejo.jpg")
	if fz != null:
		var bmz: ShaderMaterial = layer_mats["buildings"]
		bmz.set_shader_parameter("fac_azulejo", fz)
		bmz.set_shader_parameter("has_fazul", true)
	var pt := _tex("porta_lisboa.jpg")
	if pt != null:
		var bmp: ShaderMaterial = layer_mats["buildings"]
		bmp.set_shader_parameter("tex_porta", pt)
		bmp.set_shader_parameter("has_porta", true)
	var az := _tex("azulejo_azul.jpg")
	var av := _tex("azulejo_verde.jpg")
	if az != null and av != null:
		var bma: ShaderMaterial = layer_mats["buildings"]
		bma.set_shader_parameter("tex_azul", az)
		bma.set_shader_parameter("tex_verde", av)
		bma.set_shader_parameter("has_azul", true)
	var rn := _tex("reboco_normal.jpg")
	if rn != null:
		var bm: ShaderMaterial = layer_mats["buildings"]
		bm.set_shader_parameter("tex_wall_nrm", rn)
		bm.set_shader_parameter("tex_roof_nrm", _tex("telhas_normal.jpg"))
		bm.set_shader_parameter("tex_concrete", _tex("betao_cor.jpg"))
		bm.set_shader_parameter("has_relief", true)
	var f1 := _tex("fachada_moderna_1.jpg")
	if f1 != null:
		var m4: ShaderMaterial = layer_mats["buildings"]
		m4.set_shader_parameter("fac1", f1)
		m4.set_shader_parameter("fac2", _tex("fachada_moderna_2.jpg"))
		m4.set_shader_parameter("fac3", _tex("fachada_moderna_3.jpg"))
		m4.set_shader_parameter("fac4", _tex("fachada_moderna_4.jpg"))
		m4.set_shader_parameter("has_modern", true)
	print("Texturas reais: ", "sim" if asf != null else "nao (falta a pasta texturas)")


func _tex(file: String) -> Texture2D:
	var path := "res://texturas/" + file
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


## A SurfaceTool da camada "layer" no bloco onde fica o ponto p.
func _st(layer: String, p: Vector2) -> SurfaceTool:
	var key := "%s|%d|%d" % [layer, floori(p.x / CHUNK), floori(p.y / CHUNK)]
	if not layers.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if layer == "buildings":
			st.set_smooth_group(-1)   # arestas vivas
		layers[key] = st
	return layers[key]


## Transforma todas as camadas em malhas (uma por bloco) e da colisao aos edificios.
func _commit_layers() -> void:
	var n_chunks := 0
	for key in layers.keys():
		var layer: String = str(key).split("|")[0]
		var st: SurfaceTool = layers[key]
		st.generate_normals()
		if layer == "asphalt" or layer == "sett":
			st.generate_tangents()   # precisa disto para o relevo (normal map) das texturas
		var mesh := st.commit()
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = layer_mats[layer]
		if layer == "buildings":
			mi.add_to_group("chunk_far")
			mi.visibility_range_end = 900.0
			var shape := mesh.create_trimesh_shape()
			if shape != null:
				shape.backface_collision = true
				var cs := CollisionShape3D.new()
				cs.shape = shape
				var solid := StaticBody3D.new()
				solid.add_child(cs)
				add_child(solid)
		else:
			# coisas rasas nao fazem sombra (poupa muito a placa grafica)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.add_to_group("chunk")
			mi.visibility_range_end = 500.0
		add_child(mi)
		n_chunks += 1
	layers.clear()
	print("Blocos da cidade: ", n_chunks)


func _add_ground(bounds: Dictionary) -> void:
	if ter.ok:
		# Chao com relevo: uma grelha de 10 m que segue as alturas reais, por blocos
		var sk := 2                                  # de 2 em 2 pontos (10 m)
		var cells := int(CHUNK / (ter.step * sk))    # quadrados por bloco
		var nxs: int = (ter.nx - 1) / sk
		var nzs: int = (ter.nz - 1) / sk
		var cs: float = ter.step * sk
		for cj in range(0, nzs, cells):
			for ci in range(0, nxs, cells):
				var center := Vector2(ter.x0 + (float(ci) + cells * 0.5) * cs, ter.z0 + (float(cj) + cells * 0.5) * cs)
				var st := _st("ground", center)
				for j in range(cj, mini(cj + cells, nzs)):
					for i in range(ci, mini(ci + cells, nxs)):
						var xa: float = ter.x0 + float(i) * cs
						var za: float = ter.z0 + float(j) * cs
						var k: int = (j * sk) * ter.nx + i * sk
						var k2: int = k + sk * ter.nx
						var p1 := Vector3(xa, ter.hs[k] - 0.35, za)
						var p2 := Vector3(xa + cs, ter.hs[k + sk] - 0.35, za)
						var p3 := Vector3(xa + cs, ter.hs[k2 + sk] - 0.35, za + cs)
						var p4 := Vector3(xa, ter.hs[k2] - 0.35, za + cs)
						_quad(st, p1, p2, p3, p4)
	var margin := 400.0
	var min_x: float = float(bounds["min_x"])
	var max_x: float = float(bounds["max_x"])
	var min_z: float = float(bounds["min_z"])
	var max_z: float = float(bounds["max_z"])
	var plane := PlaneMesh.new()
	plane.size = Vector2(max_x - min_x + margin * 2.0, max_z - min_z + margin * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position = Vector3((max_x + min_x) / 2.0, -1.5 if ter.ok else 0.0, (max_z + min_z) / 2.0)
	mi.material_override = _make_material(Color(0.45, 0.44, 0.41))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ================================================================ ruas

## Faixa (retangulo) de a ate b, com meia-largura n, a altura y.
## Com uv = true guarda: UV.x = -1..1 de berma a berma, UV.y = metros ao longo da rua.
func _ribbon(st: SurfaceTool, a: Vector2, b: Vector2, n: Vector2, y: float, uv: bool = false, v0: float = 0.0) -> void:
	# Com relevo, parte os trocos compridos em bocados de 8 m para seguirem as colinas.
	var seg := a.distance_to(b)
	if ter.ok and seg > 8.0:
		var parts := int(ceil(seg / 8.0))
		for k in range(parts):
			var pa := a.lerp(b, float(k) / float(parts))
			var pb := a.lerp(b, float(k + 1) / float(parts))
			_ribbon_piece(st, pa, pb, n, y, uv, v0 + seg * float(k) / float(parts))
		return
	_ribbon_piece(st, a, b, n, y, uv, v0)


## Parede vertical (face do lancil) ao longo de a -> b, da altura y0 ate y1 (acima do terreno).
func _wall(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float) -> void:
	var seg := a.distance_to(b)
	var parts: int = maxi(int(ceil(seg / 8.0)), 1) if ter.ok else 1
	for k in range(parts):
		var pa := a.lerp(b, float(k) / float(parts))
		var pb := a.lerp(b, float(k + 1) / float(parts))
		var ha: float = ter.h(pa.x, pa.y)
		var hb: float = ter.h(pb.x, pb.y)
		_quad(st, Vector3(pa.x, ha + y0, pa.y), Vector3(pb.x, hb + y0, pb.y), Vector3(pb.x, hb + y1, pb.y), Vector3(pa.x, ha + y1, pa.y))


## true se o ponto p esta dentro de agua (rio Tejo, lagos) e longe de qualquer rua/ponte.
func in_water(p: Vector2) -> bool:
	for t in water_grid.get(Vector2i(floori(p.x / 50.0), floori(p.y / 50.0)), []):
		if Geometry2D.point_is_inside_triangle(p, t[0], t[1], t[2]):
			return not on_asphalt(p, 1.0)   # pontes e cais com estrada nao contam
	return false


## true se o ponto p cai em cima do asfalto de alguma rua (com "margin" metros de folga).
## Serve para nao pôr passeios, sinais, candeeiros ou carros estacionados em cima de outra rua
## (acontecia muito nas avenidas com as duas faixas separadas).
func on_asphalt(p: Vector2, margin: float = 0.2) -> bool:
	var gc := Vector2i(floori(p.x / 20.0), floori(p.y / 20.0))
	for gx in range(gc.x - 1, gc.x + 2):
		for gz in range(gc.y - 1, gc.y + 2):
			for sg in road_grid.get(Vector2i(gx, gz), []):
				var q := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
				if q.distance_to(p) < float(sg[2]) + margin:
					return true
	return false


## Altura de quem esta no passeio no ponto p: em cima do passeio (15 cm), ou rente a estrada
## perto dos cruzamentos (onde o passeio elevado e cortado).
func walk_y(p: Vector2) -> float:
	var base: float = ter.h(p.x, p.y) + road_height
	var gc := Vector2i(floori(p.x / 20.0), floori(p.y / 20.0))
	for gx in range(gc.x - 1, gc.x + 2):
		for gz in range(gc.y - 1, gc.y + 2):
			for jn in jgrid.get(Vector2i(gx, gz), []):
				var jc: Vector2 = jn[0]
				if p.distance_to(jc) < float(jn[1]) + 1.2:
					return base - 0.07
	return base + SIDEWALK


func _ribbon_piece(st: SurfaceTool, a: Vector2, b: Vector2, n: Vector2, y: float, uv: bool, v0: float) -> void:
	var v1 := v0 + a.distance_to(b)
	var p1 := Vector3(a.x + n.x, y + ter.h(a.x + n.x, a.y + n.y), a.y + n.y)
	var p2 := Vector3(a.x - n.x, y + ter.h(a.x - n.x, a.y - n.y), a.y - n.y)
	var p3 := Vector3(b.x - n.x, y + ter.h(b.x - n.x, b.y - n.y), b.y - n.y)
	var p4 := Vector3(b.x + n.x, y + ter.h(b.x + n.x, b.y + n.y), b.y + n.y)
	var verts: Array[Vector3] = [p1, p2, p3, p1, p3, p4]
	var uvs: Array[Vector2] = [Vector2(1.0, v0), Vector2(-1.0, v0), Vector2(-1.0, v1), Vector2(1.0, v0), Vector2(-1.0, v1), Vector2(1.0, v1)]
	var hw := n.length()
	for i in range(6):
		if uv:
			st.set_uv(uvs[i])
			st.set_uv2(Vector2(uvs[i].x * hw, uvs[i].y))   # em metros (para as texturas)
		st.add_vertex(verts[i])


func _add_roads(roads: Array, crossings: Array = []) -> void:
	var real_zebras := crossings.size() >= 10
	var grid: Dictionary = {}     # para encontrar a rua mais perto de cada passadeira
	# Cruzamentos: pontos que aparecem em mais do que uma rua.
	var uses: Dictionary = {}
	var nbrs: Dictionary = {}     # ponto -> pontos vizinhos (3 ou mais = cruzamento a serio)
	var node_half: Dictionary = {}   # ponto -> meia-largura da rua mais larga que la passa
	for road in roads:
		var rp: Array = road["points"]
		var rh: float = float(road["width"]) / 2.0
		for j in range(rp.size()):
			var key := Vector2i(roundi(float(rp[j][0]) * 10.0), roundi(float(rp[j][1]) * 10.0))
			uses[key] = int(uses.get(key, 0)) + 1
			node_half[key] = maxf(float(node_half.get(key, 0.0)), rh)
			if not nbrs.has(key):
				nbrs[key] = {}
			for jj in [j - 1, j + 1]:
				if jj >= 0 and jj < rp.size():
					var nk := Vector2i(roundi(float(rp[jj][0]) * 10.0), roundi(float(rp[jj][1]) * 10.0))
					nbrs[key][nk] = true
	# grelha com TODOS os trocos de rua (para saber se um ponto cai em cima de asfalto)
	road_grid.clear()
	for road in roads:
		var rp2: Array = road["points"]
		var rh2: float = float(road["width"]) / 2.0
		for j in range(rp2.size() - 1):
			var qa := Vector2(float(rp2[j][0]), float(rp2[j][1]))
			var qb := Vector2(float(rp2[j + 1][0]), float(rp2[j + 1][1]))
			var n_s := int(qa.distance_to(qb) / 10.0) + 1
			var seen: Dictionary = {}
			for t in range(n_s + 1):
				var q := qa.lerp(qb, float(t) / float(n_s))
				var gk := Vector2i(floori(q.x / 20.0), floori(q.y / 20.0))
				if seen.has(gk):
					continue
				seen[gk] = true
				if not road_grid.has(gk):
					road_grid[gk] = []
				road_grid[gk].append([qa, qb, rh2])
	var junctions: Dictionary = {}   # cruzamento -> raio da zona sem passeio
	for key in nbrs.keys():
		var nd: Dictionary = nbrs[key]
		if nd.size() >= 3:
			junctions[key] = float(node_half[key]) + 2.6
			var jc := Vector2(float(key.x) / 10.0, float(key.y) / 10.0)
			var gk0 := Vector2i(floori(jc.x / 20.0), floori(jc.y / 20.0))
			if not jgrid.has(gk0):
				jgrid[gk0] = []
			jgrid[gk0].append([jc, float(node_half[key]) + 2.6])
	# Cruzamentos: um "disco" de asfalto para nao ficarem buracos entre as ruas
	for key in junctions.keys():
		var c := Vector2(float(key.x) / 10.0, float(key.y) / 10.0)
		var r: float = float(node_half[key]) + 1.2
		var ast := _st("asphalt", c)
		for k in range(12):
			var a0 := TAU * float(k) / 12.0
			var a1 := TAU * float(k + 1) / 12.0
			var q1 := c + Vector2(cos(a0), sin(a0)) * r
			var q2 := c + Vector2(cos(a1), sin(a1)) * r
			for q in [c, q1, q2]:
				var qq: Vector2 = q
				ast.set_uv(Vector2(0.0, 0.0))
				ast.set_uv2(Vector2(qq.x, qq.y))
				ast.add_vertex(Vector3(qq.x, ter.h(qq.x, qq.y) + road_height - 0.025, qq.y))
	for road in roads:
		var pts: Array = road["points"]
		var width: float = float(road["width"])
		var half: float = width / 2.0
		var dashed: bool = width >= 5.0 and not bool(road.get("oneway", false))
		if int(road.get("lanes_fw", 1)) >= 2 or int(road.get("lanes_bw", 1)) >= 2:
			dashed = false   # o eixo vai a linha continua (desenhada com as faixas)
		var surf := "sett" if str(road.get("surface", "asphalt")) == "sett" else "asphalt"
		var fast_road: bool = str(road.get("highway", "")) in ["trunk", "trunk_link", "motorway", "motorway_link"]
		var along := 0.0
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var dir := b - a
			var seg_len := dir.length()
			if seg_len < 0.01:
				continue
			var u := dir / seg_len
			var nrm := Vector2(-u.y, u.x)
			var mid := (a + b) / 2.0
			_ribbon(_st(surf, mid), a, b, nrm * half, road_height, true, along)
			along += seg_len
			# passeio (calcada) por baixo, rente a estrada (aparece so nos cantos dos cruzamentos)
			_ribbon(_st("calcada", mid), a, b, nrm * (half + 2.2), road_height - 0.07)
			# passeio ELEVADO (15 cm) com lancil de granito, cortado perto dos cruzamentos
			var ka0 := Vector2i(roundi(a.x * 10.0), roundi(a.y * 10.0))
			var kb0 := Vector2i(roundi(b.x * 10.0), roundi(b.y * 10.0))
			var ta: float = float(junctions.get(ka0, 0.0))
			var tb: float = float(junctions.get(kb0, 0.0))
			if fast_road and seg_len - ta - tb > 0.6:
				# via rapida (2.a Circular, Av. Infante D. Henrique...): rails de protecao em vez de passeio
				var ra := a + u * ta
				var rb := b - u * tb
				for sd in [-1.0, 1.0]:
					var side_r: Vector2 = nrm * float(sd)
					var n_r := maxi(int(ceil(ra.distance_to(rb) / 6.0)), 1)
					for ri in range(n_r):
						var qa := ra.lerp(rb, float(ri) / float(n_r))
						var qb := ra.lerp(rb, float(ri + 1) / float(n_r))
						if on_asphalt((qa + qb) / 2.0 + side_r * (half + 0.6), 0.05):
							continue
						var g0: Vector2 = qa + side_r * (half + 0.6)
						var g1: Vector2 = qb + side_r * (half + 0.6)
						# faixa ondulada do rail (as duas faces) e um poste a cada bocado
						# (uma so face: o material desenha os dois lados)
						_wall(_st("rails", mid), g0, g1, road_height + 0.45, road_height + 0.78)
						var pq := g0 + side_r * 0.08
						_wall(_st("curb", mid), pq - u * 0.06, pq + u * 0.06, road_height - 0.05, road_height + 0.7)
						_wall(_st("curb", mid), pq + u * 0.06 + side_r * 0.1, pq - u * 0.06 + side_r * 0.1, road_height - 0.05, road_height + 0.7)
			elif seg_len - ta - tb > 0.6:
				var sa := a + u * ta
				var sb := b - u * tb
				var run := sa.distance_to(sb)
				var n_p := maxi(int(ceil(run / 6.0)), 1)
				for sd in [-1.0, 1.0]:
					var side: Vector2 = nrm * float(sd)
					for pi in range(n_p):
						var pa := sa.lerp(sb, float(pi) / float(n_p))
						var pb := sa.lerp(sb, float(pi + 1) / float(n_p))
						# este bocado de passeio cairia em cima de outra rua? entao nao se faz
						var pm := (pa + pb) / 2.0
						if on_asphalt(pm + side * (half + 1.2), 0.1) or on_asphalt(pa + side * (half + 0.6), 0.1) or on_asphalt(pb + side * (half + 0.6), 0.1):
							continue
						var o_walk: Vector2 = side * (half + 1.225)
						_ribbon(_st("calcada", mid), pa + o_walk, pb + o_walk, nrm * 0.975, road_height + SIDEWALK)
						var o_curb: Vector2 = side * (half + 0.125)
						_ribbon(_st("curb", mid), pa + o_curb, pb + o_curb, nrm * 0.125, road_height + SIDEWALK + 0.001)
						# faces verticais: a do lancil virada para a estrada, a de tras virada para fora
						var w0: Vector2 = pa if sd > 0.0 else pb
						var w1: Vector2 = pb if sd > 0.0 else pa
						_wall(_st("curb", mid), w0 + side * half, w1 + side * half, road_height - 0.03, road_height + SIDEWALK)
						_wall(_st("curb", mid), w1 + side * (half + 2.2), w0 + side * (half + 2.2), road_height - 0.08, road_height + SIDEWALK - 0.001)
			var last_gk := Vector2i(999999, 999999)
			for k in range(int(seg_len / 10.0) + 2):
				var gp := a + u * minf(float(k) * 10.0, seg_len)
				var gk := Vector2i(floori(gp.x / 20.0), floori(gp.y / 20.0))
				if gk == last_gk:
					continue
				last_gk = gk
				if not grid.has(gk):
					grid[gk] = []
				grid[gk].append([a, b, half])
			var mk := _st("marks", mid)
			# Faixas: separadores tracejados entre faixas do mesmo sentido; entre sentidos,
			# linha continua se houver 2 ou mais faixas para algum dos lados.
			var l_fw: int = maxi(int(road.get("lanes_fw", 1)), 1)
			var l_bw: int = int(road.get("lanes_bw", 0 if bool(road.get("oneway", false)) else 1))
			var n_l := l_fw + l_bw
			if n_l >= 2:
				var lw := width / float(n_l)
				for k in range(1, n_l):
					var off_l := -half + lw * float(k)
					var base := a + nrm * off_l
					if k == l_bw and l_bw > 0 and (l_fw >= 2 or l_bw >= 2):
						_ribbon(mk, base, base + u * seg_len, nrm * 0.08, road_height + 0.06)
					elif k != l_bw or not dashed:
						var s2 := 1.0
						while s2 < seg_len - 1.0:
							var e2 := minf(s2 + 3.0, seg_len)
							_ribbon(mk, base + u * s2, base + u * e2, nrm * 0.07, road_height + 0.06)
							s2 += 9.0
			# linhas continuas nas bermas
			if width >= 6.0:
				for sd in [-1.0, 1.0]:
					var off: Vector2 = nrm * (half - 0.35) * float(sd)
					_ribbon(mk, a + off, b + off, nrm * 0.06, road_height + 0.05)
			# passadeiras perto dos cruzamentos (so se o mapa nao tiver as reais)
			if seg_len > 16.0 and not real_zebras:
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
					_ribbon(mk, a + u * s, a + u * e, nrm * 0.1, road_height + 0.06)
					s += 7.0
	# Passadeiras reais (OpenStreetMap): atravessam a rua mais perto.
	# Ao lado de cada uma ficam pilaretes (como em Lisboa).
	if real_zebras:
		for cr in crossings:
			var cpos := Vector2(float(cr[0]), float(cr[1]))
			var best_d := 8.0
			var best: Array = []
			var gc := Vector2i(floori(cpos.x / 20.0), floori(cpos.y / 20.0))
			for gx in range(gc.x - 1, gc.x + 2):
				for gz in range(gc.y - 1, gc.y + 2):
					for sg in grid.get(Vector2i(gx, gz), []):
						var q := Geometry2D.get_closest_point_to_segment(cpos, sg[0], sg[1])
						var dd := q.distance_to(cpos)
						if dd < best_d:
							best_d = dd
							best = [q, sg[0], sg[1], sg[2]]
			if best.is_empty():
				continue
			var su: Vector2 = (best[2] - best[1]).normalized()
			var sn := Vector2(-su.y, su.x)
			var q0: Vector2 = best[0]
			var hw: float = float(best[3])
			_add_zebra(_st("marks", q0), q0 - su * 1.5, su, sn, hw)
			crossing_spots.append([q0, su, sn, hw])
			for lon in [-3.6, -2.4, 2.4, 3.6]:
				for sd in [-1.0, 1.0]:
					var bp: Vector2 = q0 + su * float(lon) + sn * (hw + 0.45) * float(sd)
					bollard_spots.append(Transform3D(Basis(), Vector3(bp.x, walk_y(Vector2(bp.x, bp.y)) + 0.45, bp.y)))


## Letreiros das lojas e cafes REAIS (nomes do OpenStreetMap), na parede do predio mais perto:
## cor conforme o tipo (farmacia verde com cruz, cafe castanho, supermercados com a cor da marca)
## e toldo nos cafes, restaurantes, bares e pastelarias.
func _add_shop_signs(shops: Array, buildings: Array) -> void:
	if shops.is_empty():
		return
	# Paredes dos edificios numa grelha de 30 m (para encontrar a mais perto depressa)
	var walls: Dictionary = {}
	for bd in buildings:
		var poly := PackedVector2Array()
		for p in bd["points"]:
			poly.append(Vector2(p[0], p[1]))
		var n := poly.size()
		if n < 3:
			continue
		for i in range(n):
			var a := poly[i]
			var b := poly[(i + 1) % n]
			if a.distance_to(b) < 2.5:
				continue
			var mid := (a + b) / 2.0
			var out := Vector2(-(b - a).y, (b - a).x).normalized()
			if Geometry2D.is_point_in_polygon(mid + out * 0.1, poly):
				out = -out
			var key := Vector2i(floori(mid.x / 30.0), floori(mid.y / 30.0))
			if not walls.has(key):
				walls[key] = []
			walls[key].append([a, b, out])
	var boards: Dictionary = {}    # cor -> Array[Transform3D]
	var awnings: Dictionary = {}
	var crosses: Array[Transform3D] = []
	var placed: Array[Vector2] = []
	var n_signs := 0
	for sh in shops:
		var sp := Vector2(float(sh["pos"][0]), float(sh["pos"][1]))
		var best_d := 20.0
		var best: Array = []
		var gc := Vector2i(floori(sp.x / 30.0), floori(sp.y / 30.0))
		for gx in range(gc.x - 1, gc.x + 2):
			for gz in range(gc.y - 1, gc.y + 2):
				for w in walls.get(Vector2i(gx, gz), []):
					var q := Geometry2D.get_closest_point_to_segment(sp, w[0], w[1])
					var dd := q.distance_to(sp)
					if dd < best_d:
						best_d = dd
						best = [q, w[0], w[1], w[2]]
		if best.is_empty():
			continue
		var wa: Vector2 = best[1]
		var wb: Vector2 = best[2]
		var out: Vector2 = best[3]
		var along := (wb - wa).normalized()
		var wall_len := wa.distance_to(wb)
		var nm := str(sh["name"])
		var cat := str(sh["cat"])
		var w_board := clampf(float(nm.length()) * 0.17 + 0.5, 1.2, minf(wall_len - 0.4, 5.5))
		if w_board < 0.8:
			continue
		# ao longo da parede, sem ficar por cima de outro letreiro
		var q_best: Vector2 = best[0]
		var t_on := clampf(q_best.distance_to(wa), w_board / 2.0 + 0.2, wall_len - w_board / 2.0 - 0.2)
		var q0 := wa + along * t_on
		for _try in range(4):
			var clash := false
			for pq in placed:
				if pq.distance_to(q0) < w_board * 0.6 + 0.6:
					clash = true
					break
			if not clash:
				break
			t_on = fmod(t_on + w_board + 0.4, maxf(wall_len, 0.1))
			q0 = wa + along * t_on
		placed.append(q0)
		shop_fronts.append([q0, out, along, cat])
		var base: float = walk_y(Vector2(q0.x, q0.y))
		var center := q0 + out * 0.1
		var col := _shop_color(cat, nm)
		var face := Basis(Vector3(along.x, 0.0, along.y), Vector3.UP, Vector3(out.x, 0.0, out.y))
		var bt := Transform3D(face * Basis.from_scale(Vector3(w_board, 0.55, 0.08)), Vector3(center.x, base + 3.1, center.y))
		if not boards.has(col):
			var arr0: Array[Transform3D] = []
			boards[col] = arr0
		var list_b: Array = boards[col]
		list_b.append(bt)
		if cat == "farmacia":
			var cp := q0 + out * 0.6
			crosses.append(Transform3D(face * Basis.from_scale(Vector3(0.5, 0.16, 0.06)), Vector3(cp.x, base + 3.9, cp.y)))
			crosses.append(Transform3D(face * Basis.from_scale(Vector3(0.16, 0.5, 0.06)), Vector3(cp.x, base + 3.9, cp.y)))
		if cat in ["cafe", "restaurante", "bar", "pastelaria"]:
			var ap := q0 + out * 0.6
			var tilt := face * Basis(Vector3.RIGHT, deg_to_rad(22.0))   # desce para fora
			var awt := Transform3D(tilt * Basis.from_scale(Vector3(w_board + 0.3, 0.05, 1.2)), Vector3(ap.x, base + 2.6, ap.y))
			var acol := col.darkened(0.25)
			if not awnings.has(acol):
				var arr1: Array[Transform3D] = []
				awnings[acol] = arr1
			var list_a: Array = awnings[acol]
			list_a.append(awt)
		# o nome, em letras brancas (ou escuras nos letreiros claros)
		var lbl := Label3D.new()
		lbl.text = nm
		lbl.pixel_size = 0.0045
		lbl.font_size = clampi(int((w_board - 0.2) / (float(maxi(nm.length(), 1)) * 0.55 * 0.0045)), 16, 44)
		lbl.outline_size = 0
		lbl.modulate = Color(0.08, 0.08, 0.08) if col.get_luminance() > 0.6 else Color(1.0, 1.0, 1.0)
		lbl.double_sided = false
		lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		lbl.visibility_range_end = 70.0
		lbl.position = Vector3(center.x + out.x * 0.05, base + 3.1, center.y + out.y * 0.05)
		lbl.rotation.y = atan2(out.x, out.y)
		lbl.add_to_group("sign_text")
		add_child(lbl)
		n_signs += 1
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)
	for col in boards.keys():
		var arr: Array[Transform3D] = []
		arr.assign(boards[col])
		var m := _make_material(col)
		m.roughness = 0.5
		_add_multimesh_chunked(box, m, arr, [])
	for col in awnings.keys():
		var arr2: Array[Transform3D] = []
		arr2.assign(awnings[col])
		var m2 := _make_material(col)
		m2.roughness = 0.9
		_add_multimesh_chunked(box, m2, arr2, [])
	if not crosses.is_empty():
		var green := _make_material(Color(0.1, 0.9, 0.3))
		green.emission_enabled = true
		green.emission = Color(0.1, 0.9, 0.3)
		green.emission_energy_multiplier = 1.5
		_add_multimesh_chunked(box, green, crosses, [])
	print("Letreiros de lojas e cafes reais: ", n_signs)


func _shop_color(cat: String, nm: String) -> Color:
	var low := nm.to_lower()
	if low.contains("continente"):
		return Color(0.85, 0.08, 0.08)
	if low.contains("pingo doce"):
		return Color(0.2, 0.55, 0.25)
	if low.contains("lidl"):
		return Color(0.0, 0.3, 0.62)
	if low.contains("auchan"):
		return Color(0.85, 0.1, 0.15)
	if low.contains("minipreço") or low.contains("minipreco"):
		return Color(0.85, 0.1, 0.1)
	match cat:
		"cafe":
			return Color(0.33, 0.2, 0.12)
		"restaurante":
			return Color(0.45, 0.08, 0.08)
		"bar":
			return Color(0.08, 0.08, 0.1)
		"farmacia":
			return Color(0.08, 0.5, 0.25)
		"banco":
			return Color(0.08, 0.2, 0.5)
		"supermercado":
			return Color(0.9, 0.45, 0.05)
		"pastelaria":
			return Color(0.55, 0.36, 0.2)
		"correios":
			return Color(0.8, 0.1, 0.1)
		"clinica":
			return Color(0.92, 0.94, 0.96)
	return Color(0.14, 0.14, 0.17)


## Poe os objetos reais (pasta objetos) nos sitios certos e desenha-os.
## Rua mais perto de p: [ponto na berma do eixo, direcao da rua, meia-largura] (ou [] se nao houver).
func _nearest_road(p: Vector2) -> Array:
	var gc := Vector2i(floori(p.x / 20.0), floori(p.y / 20.0))
	var best := INF
	var res: Array = []
	for gx in range(gc.x - 2, gc.x + 3):
		for gz in range(gc.y - 2, gc.y + 3):
			for sg in road_grid.get(Vector2i(gx, gz), []):
				var a: Vector2 = sg[0]
				var b: Vector2 = sg[1]
				var q := Geometry2D.get_closest_point_to_segment(p, a, b)
				var d := q.distance_to(p)
				if d < best and a.distance_to(b) > 0.5:
					best = d
					res = [q, (b - a).normalized(), float(sg[2])]
	return res


## Metro (sinal com o M nas entradas reais), paragens de autocarro (abrigo nas paragens reais) e
## pessoas recortadas das imagens do Gemini (figuras planas paradas nas paragens e a porta das lojas).
func _add_street_life(data: Dictionary) -> void:
	# --- sinais do Metro
	var m_tex := _tex("metro_m.png")
	var e_tex := _tex("metro_entrada.png")
	var n_metro := 0
	if m_tex != null:
		var face_mat := StandardMaterial3D.new()
		face_mat.albedo_texture = m_tex
		face_mat.emission_enabled = true
		face_mat.emission_texture = m_tex
		face_mat.emission_energy_multiplier = 0.35
		var pole_mat := _make_material(Color(0.35, 0.36, 0.38))
		var ent_mat := StandardMaterial3D.new()
		if e_tex != null:
			ent_mat.albedo_texture = e_tex
		for m in data.get("metro", []):
			var mp := Vector2(float(m["pos"][0]), float(m["pos"][1]))
			var y := walk_y(mp)
			var root := Node3D.new()
			root.position = Vector3(mp.x, y, mp.y)
			var nr := _nearest_road(mp)
			if not nr.is_empty():
				var dir: Vector2 = nr[1]
				root.rotation.y = atan2(dir.x, dir.y)
			add_child(root)
			var pole := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.06
			cyl.bottom_radius = 0.07
			cyl.height = 3.0
			pole.mesh = cyl
			pole.position.y = 1.5
			pole.material_override = pole_mat
			pole.visibility_range_end = 220.0
			root.add_child(pole)
			# cubo de 0.75 m com o M nas 4 faces
			for i in range(4):
				var q := MeshInstance3D.new()
				var qm := QuadMesh.new()
				qm.size = Vector2(0.75, 0.9)
				q.mesh = qm
				q.material_override = face_mat
				q.rotation.y = float(i) * PI / 2.0
				q.position = Vector3(sin(float(i) * PI / 2.0) * 0.375, 3.35, cos(float(i) * PI / 2.0) * 0.375)
				q.visibility_range_end = 220.0
				root.add_child(q)
			if e_tex != null:
				for sd in [-1.0, 1.0]:
					var plate := MeshInstance3D.new()
					var pm := QuadMesh.new()
					pm.size = Vector2(0.6, 0.26)
					plate.mesh = pm
					plate.material_override = ent_mat
					plate.position = Vector3(0.0, 2.7, 0.075 * float(sd))
					plate.rotation.y = 0.0 if float(sd) > 0.0 else PI
					plate.visibility_range_end = 120.0
					root.add_child(plate)
			n_metro += 1
	# --- paragens de autocarro: abrigo simples (telhado, costas de vidro fosco, banco, poste)
	var stops: Array = data.get("bus_stops", [])
	var shelter_xf: Array[Transform3D] = []
	var stop_spots: Array = []
	for bs in stops:
		var bp := Vector2(float(bs["pos"][0]), float(bs["pos"][1]))
		var nr2 := _nearest_road(bp)
		if nr2.is_empty():
			continue
		var q0: Vector2 = nr2[0]
		var rd: Vector2 = nr2[1]
		var half: float = nr2[2]
		var side := bp - q0
		var nrm := Vector2(-rd.y, rd.x)
		if side.dot(nrm) < 0.0:
			nrm = -nrm
		var sp := q0 + nrm * (half + 1.6)
		if on_asphalt(sp, 0.2):
			continue
		var face := atan2(-nrm.x, -nrm.y)   # o abrigo fica virado para a estrada
		shelter_xf.append(Transform3D(Basis(Vector3.UP, face), Vector3(sp.x, walk_y(sp), sp.y)))
		stop_spots.append([sp, nrm, rd])
	if not shelter_xf.is_empty():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_box_into(st, Vector3(0.0, 2.45, -0.1), Vector3(3.2, 0.08, 1.5), Color(0.25, 0.27, 0.3))
		_box_into(st, Vector3(0.0, 1.35, -0.8), Vector3(3.2, 2.1, 0.05), Color(0.55, 0.66, 0.72))
		_box_into(st, Vector3(-1.55, 1.2, -0.1), Vector3(0.08, 2.4, 0.08), Color(0.25, 0.27, 0.3))
		_box_into(st, Vector3(1.55, 1.2, -0.1), Vector3(0.08, 2.4, 0.08), Color(0.25, 0.27, 0.3))
		_box_into(st, Vector3(0.0, 0.45, -0.55), Vector3(2.0, 0.06, 0.4), Color(0.45, 0.3, 0.18))
		_box_into(st, Vector3(1.9, 1.4, 0.4), Vector3(0.06, 2.8, 0.06), Color(0.25, 0.27, 0.3))
		_box_into(st, Vector3(1.9, 2.6, 0.4), Vector3(0.5, 0.35, 0.04), Color(0.95, 0.78, 0.1))
		st.generate_normals()
		var smat := StandardMaterial3D.new()
		smat.vertex_color_use_as_albedo = true
		smat.roughness = 0.6
		smat.cull_mode = BaseMaterial3D.CULL_DISABLED
		CarMesh.style_material(smat)
		_add_multimesh_chunked(st.commit(), smat, shelter_xf, [], false, 180.0, "chunk_obj")
	# --- pessoas recortadas (Sprite3D virados para a camara, so na vertical)
	var faces: Array = []
	var dir := DirAccess.open("res://texturas/recortes")
	if dir != null:
		for f in dir.get_files():
			if f.to_lower().ends_with(".png"):
				var tx := _tex("recortes/" + f)
				if tx != null:
					faces.append(tx)
	var n_people := 0
	if not faces.is_empty():
		var spots: Array = []
		for ss in stop_spots:
			var sp2: Vector2 = ss[0]
			var nm2: Vector2 = ss[1]
			var rd2: Vector2 = ss[2]
			# a espera do autocarro: a frente do abrigo, entre o abrigo e a estrada
			spots.append(sp2 - nm2 * 0.7 + rd2 * 0.6)
			spots.append(sp2 - nm2 * 0.5 - rd2 * 1.0)
		var k := 0
		for sf in shop_fronts:
			k += 1
			if k % 4 == 1:
				var q1: Vector2 = sf[0]
				var out1: Vector2 = sf[1]
				var al1: Vector2 = sf[2]
				spots.append(q1 + out1 * 1.1 + al1 * (float(k % 3) - 1.0) * 1.5)
		var seed_i := 0
		for p in spots:
			seed_i += 1
			if seed_i % 2 == 0 and spots.size() > 160:
				continue
			var spr := Sprite3D.new()
			var tex: Texture2D = faces[(seed_i * 7) % faces.size()]
			spr.texture = tex
			spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			spr.shaded = false
			spr.pixel_size = 1.72 / float(tex.get_height())
			spr.position = Vector3(p.x, walk_y(p) + 0.86, p.y)
			spr.visibility_range_end = 90.0
			spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(spr)
			n_people += 1
	print("Metro: ", n_metro, " sinais | Paragens: ", shelter_xf.size(), " | Pessoas recortadas: ", n_people)


## Caixa (centro, tamanho) com cor de vertice, para meshes simples feitos por codigo.
func _box_into(st: SurfaceTool, c: Vector3, sz: Vector3, col: Color) -> void:
	var h := sz / 2.0
	var v := [
		c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(-h.x, h.y, -h.z),
		c + Vector3(-h.x, -h.y, h.z), c + Vector3(h.x, -h.y, h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z)]
	var quads := [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]
	st.set_color(col)
	for qd in quads:
		var a: Vector3 = v[qd[0]]
		var b: Vector3 = v[qd[1]]
		var cc: Vector3 = v[qd[2]]
		var d: Vector3 = v[qd[3]]
		# ordem dos vertices no sentido dos ponteiros do relogio visto de fora (frente no Godot)
		st.add_vertex(a)
		st.add_vertex(cc)
		st.add_vertex(b)
		st.add_vertex(a)
		st.add_vertex(d)
		st.add_vertex(cc)


func _place_objects(data: Dictionary) -> void:
	if obj == null:
		return
	var k := 0
	# trotinetes e marcos do correio a porta das lojas reais
	for sf in shop_fronts:
		k += 1
		var q0: Vector2 = sf[0]
		var out: Vector2 = sf[1]
		var along: Vector2 = sf[2]
		var cat: String = sf[3]
		var face := atan2(out.x, out.y)   # virado para a rua
		if cat == "correios" or k % 23 == 0:
			var mp := q0 + out * 1.0 - along * 1.4
			obj.call("add", "correio", Transform3D(Basis(Vector3.UP, face), Vector3(mp.x, walk_y(Vector2(mp.x, mp.y)), mp.y)))
		elif k % 3 == 0 and cat in ["cafe", "restaurante", "bar", "loja", "pastelaria"]:
			var tp := q0 + out * 1.3 + along * 1.6
			obj.call("add", "trotinete", Transform3D(Basis(Vector3.UP, atan2(-along.x, -along.y) + 0.3), Vector3(tp.x, walk_y(Vector2(tp.x, tp.y)), tp.y)))
		# esplanadas a porta dos cafes, pastelarias e restaurantes (1 ou 2 mesas)
		if cat in ["cafe", "pastelaria", "restaurante", "bar"]:
			for side in ([-1.0, 1.0] if k % 2 == 0 else [0.0]):
				var ep := q0 + out * 1.5 + along * 2.4 * float(side)
				if not on_asphalt(ep, 0.6):
					obj.call("add", "esplanada", Transform3D(Basis(Vector3.UP, face + 0.2 * float(side)), Vector3(ep.x, walk_y(ep), ep.y)))
		# floreiras encostadas a parede, ao lado da porta
		if k % 2 == 1 and cat in ["loja", "cafe", "pastelaria", "restaurante", "farmacia", "clinica"]:
			var fp := q0 + out * 0.55 + along * 1.9
			obj.call("add", "floreira", Transform3D(Basis(Vector3.UP, face), Vector3(fp.x, walk_y(fp), fp.y)))
		# bicicletas encostadas a parede
		if k % 7 == 3:
			var bkp := q0 + out * 0.5 - along * 2.6
			obj.call("add", "bicicleta", Transform3D(Basis(Vector3.UP, atan2(-along.x, -along.y)), Vector3(bkp.x, walk_y(bkp), bkp.y)))
		# papeleiras junto ao lancil
		if k % 5 == 2:
			var pp := q0 + out * 1.9 - along * 3.5
			if not on_asphalt(pp, 0.3):
				obj.call("add", "papeleira", Transform3D(Basis(Vector3.UP, face), Vector3(pp.x, walk_y(pp), pp.y)))
		# quiosques de jornais, poucos
		if k % 41 == 20 and cat in ["loja", "cafe", "pastelaria", "banco"]:
			var kp := q0 + out * 1.7 + along * 4.0
			if not on_asphalt(kp, 1.2):
				obj.call("add", "quiosque", Transform3D(Basis(Vector3.UP, face), Vector3(kp.x, walk_y(kp), kp.y)))
	# bancos de jardim nos passeios das ruas mais calmas, a cada ~70 m, virados para a rua
	if bool(obj.call("has", "banco")):
		var pbx := _building_boxes(data["buildings"])
		var n_b := 0
		for road in data["roads"]:
			if not (str(road.get("highway", "")) in ["residential", "tertiary", "secondary", "pedestrian", "living_street", "unclassified"]):
				continue
			var rpts: Array = road["points"]
			var rhalf: float = float(road["width"]) / 2.0
			var acc := 35.0
			var sd_b := 1.0
			for i in range(rpts.size() - 1):
				var ra := Vector2(rpts[i][0], rpts[i][1])
				var rb := Vector2(rpts[i + 1][0], rpts[i + 1][1])
				var sl := ra.distance_to(rb)
				if sl < 0.5:
					continue
				var ru := (rb - ra) / sl
				var rn := Vector2(-ru.y, ru.x)
				var s0 := acc
				while s0 < sl:
					var bp := ra + ru * s0 + rn * sd_b * (rhalf + 1.75)
					if not on_asphalt(bp, 0.4) and not _inside_building(bp, pbx[0], pbx[1]):
						var yaw_b := atan2(-ru.x, -ru.y)
						obj.call("add", "banco", Transform3D(Basis(Vector3.UP, yaw_b), Vector3(bp.x, walk_y(bp), bp.y)))
						n_b += 1
					sd_b = -sd_b
					s0 += 70.0
				acc = s0 - sl
		print("Bancos de jardim: ", n_b)
	# semaforos de peoes nas passadeiras que ficam junto a semaforos
	var signals: Array = data.get("signals", [])
	for cs in crossing_spots:
		var q1: Vector2 = cs[0]
		var near := false
		for sg in signals:
			if Vector2(float(sg[0]), float(sg[1])).distance_to(q1) < 30.0:
				near = true
				break
		if not near:
			continue
		var sn: Vector2 = cs[2]
		var hw: float = cs[3]
		for sd in [-1.0, 1.0]:
			var lp: Vector2 = q1 + sn * (hw + 0.6) * float(sd)
			obj.call("add", "semaforo_peoes", Transform3D(Basis(Vector3.UP, atan2(sn.x * float(sd), sn.y * float(sd))), Vector3(lp.x, walk_y(Vector2(lp.x, lp.y)), lp.y)))
	# tampas de esgoto no asfalto
	for road in data["roads"]:
		var pts: Array = road["points"]
		var half: float = float(road["width"]) / 2.0
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var seg := a.distance_to(b)
			if seg < 30.0:
				continue
			var u := (b - a) / seg
			var nrm := Vector2(-u.y, u.x)
			var s := 15.0
			while s < seg - 10.0:
				var mp2 := a + u * s + nrm * half * 0.45
				obj.call("add", "tampa", Transform3D(Basis(Vector3.UP, s), Vector3(mp2.x, ter.h(mp2.x, mp2.y) + road_height + 0.012, mp2.y)))
				s += 55.0
	obj.call("build", self)


## Carros estacionados nas ruas residenciais (meio em cima do passeio, como em Lisboa).
## Poucos modelos diferentes, desenhados com MultiMesh por bloco: pesa pouco.
func _add_parked_cars(roads: Array) -> void:
	var colors: Array[Color] = [Color(0.55, 0.56, 0.58), Color(0.85, 0.86, 0.87), Color(0.06, 0.06, 0.07),
		Color(0.30, 0.31, 0.33), Color(0.10, 0.17, 0.35), Color(0.55, 0.06, 0.06)]
	var variants: Array = []
	for i in range(6):
		var kind: int = CarMesh.HATCH if i % 2 == 0 else CarMesh.SEDAN
		var info: Dictionary = CarMesh.build_car(kind, colors[i], colors[i], true)
		variants.append(info["mesh"])
	var spots: Array = []
	for i in range(variants.size()):
		var empty: Array[Transform3D] = []
		spots.append(empty)
	# pontas de rua que sao cruzamentos (nao se estaciona perto delas)
	var uses: Dictionary = {}
	for road in roads:
		for p in road["points"]:
			var key := Vector2i(roundi(float(p[0]) * 10.0), roundi(float(p[1]) * 10.0))
			uses[key] = int(uses.get(key, 0)) + 1
	var count := 0
	for road in roads:
		var hw := str(road.get("highway", ""))
		if not (hw in ["residential", "tertiary", "unclassified", "living_street", "secondary"]):
			continue
		if bool(road.get("roundabout", false)):
			continue
		var width: float = float(road["width"])
		if width < 6.0:
			continue
		var half := width / 2.0
		var oneway := bool(road.get("oneway", false))
		var pts: Array = road["points"]
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var seg := a.distance_to(b)
			if seg < 16.0:
				continue
			var u := (b - a) / seg
			var nrm := Vector2(-u.y, u.x)
			var ka := Vector2i(roundi(a.x * 10.0), roundi(a.y * 10.0))
			var kb := Vector2i(roundi(b.x * 10.0), roundi(b.y * 10.0))
			var s0 := 12.0 if int(uses.get(ka, 0)) >= 2 else 4.0
			var s1 := seg - (12.0 if int(uses.get(kb, 0)) >= 2 else 4.0)
			for sd in [1.0, -1.0]:
				var side: float = sd
				var s := s0
				while s < s1:
					var r := absf(sin(a.x * 3.1 + a.y * 1.7 + s * 0.91 + side * 5.0))
					if r <= 0.38 and obj != null:
						# lugares vazios: as vezes uma mota ou um ecoponto
						var cq := a + u * s + nrm * side * (half + 0.45)
						var gy0: float = ter.h(cq.x, cq.y) + road_height - 0.02
						var fq := u if side > 0.0 else -u
						if r > 0.24 and r < 0.33 and bool(obj.call("has", "mota")):
							obj.call("add", "mota", Transform3D(Basis(Vector3.UP, atan2(-fq.x, -fq.y)), Vector3(cq.x, gy0, cq.y)))
						elif r < 0.05 and bool(obj.call("has", "lixo")):
							var bq := a + u * s + nrm * side * (half + 1.1)
							obj.call("add", "lixo", Transform3D(Basis(Vector3.UP, atan2(-u.x, -u.y)), Vector3(bq.x, walk_y(Vector2(bq.x, bq.y)), bq.y)))
					if r > 0.38:   # ha lugares vazios
						var c := a + u * s + nrm * side * (half + 0.45)
						if on_asphalt(c, 0.1) or on_asphalt(c + u * 2.0, 0.1) or on_asphalt(c - u * 2.0, 0.1):
							s += 5.6
							continue   # cairia em cima de outra rua
						# na faixa da direita viram para a frente; do outro lado, ao contrario
						var f := u if (side > 0.0 or oneway) else -u
						var yaw := atan2(-f.x, -f.y)
						var v := int(r * 1000.0) % variants.size()
						var arr: Array[Transform3D] = spots[v]
						arr.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(c.x, ter.h(c.x, c.y) + road_height - 0.02, c.y)))
						count += 1
					s += 5.6
			if count > 3500:
				break
		if count > 3500:
			break
	var solid := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, 4.2)
	for i in range(variants.size()):
		var arr: Array[Transform3D] = spots[i]
		_add_multimesh_chunked(variants[i], null, arr, [])
		for t in arr:
			var cs := CollisionShape3D.new()
			cs.shape = box
			cs.transform = t.translated_local(Vector3(0.0, 0.8, 0.0))
			solid.add_child(cs)
	add_child(solid)
	print("Carros estacionados: ", count)


## Passadeira: riscas brancas de 3 m, paralelas a rua, ao longo da largura.
func _add_zebra(st: SurfaceTool, start: Vector2, u: Vector2, nrm: Vector2, half: float) -> void:
	var o := -half + 0.6
	while o < half - 0.5:
		var p := start + nrm * o
		_ribbon(st, p, p + u * 3.0, nrm * 0.25, road_height + 0.05)
		o += 1.0


## Malha plana feita de triangulos (lista x, z, x, z, ...) na camada "layer", a altura y.
func _tri_layer(tris: Array, layer: String, y: float) -> void:
	var i := 0
	while i + 5 < tris.size():
		var a := Vector2(float(tris[i]), float(tris[i + 1]))
		var b := Vector2(float(tris[i + 2]), float(tris[i + 3]))
		var c := Vector2(float(tris[i + 4]), float(tris[i + 5]))
		_tri_sub(layer, a, b, c, y, 0)
		i += 6


## Triangulo plano que segue o relevo (divide-se em 4 enquanto for grande).
func _tri_sub(layer: String, a: Vector2, b: Vector2, c: Vector2, y: float, depth: int) -> void:
	var longest := maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
	if ter.ok and longest > 12.0 and depth < 6:
		var ab := (a + b) / 2.0
		var bc := (b + c) / 2.0
		var ca := (c + a) / 2.0
		_tri_sub(layer, a, ab, ca, y, depth + 1)
		_tri_sub(layer, ab, b, bc, y, depth + 1)
		_tri_sub(layer, ca, bc, c, y, depth + 1)
		_tri_sub(layer, ab, bc, ca, y, depth + 1)
		return
	var st := _st(layer, (a + b + c) / 3.0)
	for v in [a, b, c]:
		var q: Vector2 = v
		st.add_vertex(Vector3(q.x, y + ter.h(q.x, q.y), q.y))


func _add_water(tris: Array) -> void:
	if tris.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var i := 0
	while i + 5 < tris.size():
		# guarda o triangulo numa grelha de 50 m (para saber se o carro caiu a agua)
		var ta := Vector2(float(tris[i]), float(tris[i + 1]))
		var tb := Vector2(float(tris[i + 2]), float(tris[i + 3]))
		var tc := Vector2(float(tris[i + 4]), float(tris[i + 5]))
		var lo := Vector2(minf(ta.x, minf(tb.x, tc.x)), minf(ta.y, minf(tb.y, tc.y)))
		var hi := Vector2(maxf(ta.x, maxf(tb.x, tc.x)), maxf(ta.y, maxf(tb.y, tc.y)))
		for gx in range(floori(lo.x / 50.0), floori(hi.x / 50.0) + 1):
			for gz in range(floori(lo.y / 50.0), floori(hi.y / 50.0) + 1):
				var wk := Vector2i(gx, gz)
				if not water_grid.has(wk):
					water_grid[wk] = []
				water_grid[wk].append([ta, tb, tc])
		st.add_vertex(Vector3(float(tris[i]), 0.22, float(tris[i + 1])))
		st.add_vertex(Vector3(float(tris[i + 2]), 0.22, float(tris[i + 3])))
		st.add_vertex(Vector3(float(tris[i + 4]), 0.22, float(tris[i + 5])))
		i += 6
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _shader_mat(WATER_SHADER)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	print("Rio: ", int(tris.size() / 6.0), " triangulos")


## Pracas e zonas pedonais (calcada) e jardins (relva).
func _add_areas(areas: Array) -> void:
	for ar in areas:
		var kind := str(ar["kind"])
		var tris: Array = ar["tris"]
		if kind == "park":
			_tri_layer(tris, "park", road_height - 0.14)
		else:
			_tri_layer(tris, "calcada", road_height - 0.12)


## Ruas so para peoes (ex.: Rua Augusta): calcada, sem carros.
func _add_paths(paths: Array) -> void:
	for pth in paths:
		var pts: Array = pth["points"]
		var half: float = float(pth["width"]) / 2.0
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(b) < 0.01:
				continue
			var u := (b - a).normalized()
			_ribbon(_st("calcada", (a + b) / 2.0), a, b, Vector2(-u.y, u.x) * half, road_height - 0.09)


## Carris do eletrico (bitola de 90 cm, como em Lisboa).
func _add_trams_rails(lines: Array) -> void:
	for line in lines:
		for i in range(line.size() - 1):
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			if a.distance_to(b) < 0.01:
				continue
			var u := (b - a).normalized()
			var nrm := Vector2(-u.y, u.x)
			var st := _st("rails", (a + b) / 2.0)
			for sd in [-0.45, 0.45]:
				var off: Vector2 = nrm * float(sd)
				_ribbon(st, a + off, b + off, nrm * 0.04, road_height + 0.03)


# ================================================================ edificios

func _add_buildings(buildings: Array) -> void:
	var skipped := 0
	# Cores tipicas das fachadas de Lisboa (quando o mapa nao diz a cor real).
	var palette: Array[Color] = [
		Color(0.87, 0.73, 0.42),   # amarelo pombalino
		Color(0.89, 0.65, 0.58),   # rosa
		Color(0.92, 0.88, 0.78),   # creme
		Color(0.67, 0.75, 0.83),   # azul claro
		Color(0.93, 0.91, 0.86),   # branco
		Color(0.80, 0.53, 0.38),   # terracota
		Color(0.76, 0.80, 0.66),   # verde claro
		Color(0.90, 0.79, 0.55),   # ocre
		Color(0.97, 0.95, 0.90),   # branco-cal
		Color(0.62, 0.62, 0.60),   # cinzento (betao)
		Color(0.78, 0.66, 0.52),   # areia
		Color(0.70, 0.45, 0.40),   # tijolo
		Color(0.85, 0.80, 0.70),   # bege
		Color(0.55, 0.65, 0.72),   # azul acinzentado
	]
	var idx := 0
	for b in buildings:
		idx += 1
		var poly := PackedVector2Array()
		for p in b["points"]:
			poly.append(Vector2(p[0], p[1]))
		var n := poly.size()
		if n < 3:
			skipped += 1
			continue
		var h: float = float(b["height"])
		var centroid := Vector2.ZERO
		for v in poly:
			centroid += v
		centroid /= float(n)
		var st := _st("buildings", centroid)
		# Com relevo: as paredes comecam um pouco abaixo do ponto mais baixo do terreno
		# e o telhado fica a "altura do predio" acima da media do terreno.
		var base := 0.0
		if ter.ok:
			var hmin := INF
			var hsum := 0.0
			for v in poly:
				var hv: float = ter.h(v.x, v.y)
				hmin = minf(hmin, hv)
				hsum += hv
			base = hmin - 1.0
			h += hsum / float(n)
		var wall_color: Color = palette[int(absf(sin(centroid.x * 0.731 + centroid.y * 1.913) * 9973.0)) % palette.size()]
		# um pouco mais claro ou escuro (nenhum predio igual ao do lado)
		var tint := 0.88 + 0.24 * absf(sin(centroid.x * 2.17 + centroid.y * 0.53))
		wall_color = Color(minf(wall_color.r * tint, 1.0), minf(wall_color.g * tint, 1.0), minf(wall_color.b * tint, 1.0))
		var real_col: String = str(b.get("color", ""))
		if real_col.begins_with("#"):
			wall_color = Color.html(real_col)
		# Estilo (no canal alfa da cor): 0 = simples, 0.35 = azulejos, 0.75 = varandas de ferro
		var r := absf(sin(centroid.x * 12.9898 + centroid.y * 78.233))
		var style := 0.0
		if r < 0.16:
			style = 0.35
		elif r > 0.55:
			style = 0.75
		# predios altos e grandes (Expo, Olivais, torres): fachada moderna de vidro/betao
		if float(b["height"]) >= 28.0 and absf(_poly_area(poly)) >= 300.0:
			style = 0.95
		st.set_color(Color(wall_color.r, wall_color.g, wall_color.b, style))
		# UV.x = altura do chao junto ao predio (o shader conta os andares a partir dai)
		st.set_uv(Vector2(base + 1.0 if ter.ok else 0.0, 0.0))
		# Paredes
		for i in range(n):
			var p1 := poly[i]
			var p2 := poly[(i + 1) % n]
			if p1.distance_to(p2) < 0.05:
				continue
			_quad(st, Vector3(p1.x, base, p1.y), Vector3(p2.x, base, p2.y), Vector3(p2.x, h, p2.y), Vector3(p1.x, h, p1.y))
			# Cornija: uma faixa de pedra saliente perto do topo (da relevo a fachada)
			if h - maxf(base, 0.0) > 6.0:
				var e := (p2 - p1).normalized()
				var out := Vector2(-e.y, e.x)
				if Geometry2D.is_point_in_polygon((p1 + p2) / 2.0 + out * 0.1, poly):
					out = -out
				var o1 := p1 + out * 0.35
				var o2 := p2 + out * 0.35
				var y0 := h - 0.75
				var y1 := h - 0.45
				_quad(st, Vector3(p1.x, y1, p1.y), Vector3(p2.x, y1, p2.y), Vector3(o2.x, y1, o2.y), Vector3(o1.x, y1, o1.y))
				_quad(st, Vector3(o1.x, y0, o1.y), Vector3(o2.x, y0, o2.y), Vector3(o2.x, y1, o2.y), Vector3(o1.x, y1, o1.y))
				_quad(st, Vector3(p1.x, y0, p1.y), Vector3(p2.x, y0, p2.y), Vector3(o2.x, y0, o2.y), Vector3(o1.x, y0, o1.y))
		# Telhado: de 4 aguas nos predios pequenos e convexos, plano nos outros
		var hull := Geometry2D.convex_hull(poly)
		var area := absf(_poly_area(poly))
		if hull.size() - 1 == n and n <= 8 and area < 900.0 and style < 0.9:
			var apex := Vector3(centroid.x, h + clampf(sqrt(area) * 0.16, 1.2, 3.5), centroid.y)
			for i in range(n):
				var p1 := poly[i]
				var p2 := poly[(i + 1) % n]
				st.add_vertex(Vector3(p1.x, h, p1.y))
				st.add_vertex(Vector3(p2.x, h, p2.y))
				st.add_vertex(apex)
		else:
			var tris := Geometry2D.triangulate_polygon(poly)
			if tris.is_empty():
				skipped += 1
				continue
			for i in range(0, tris.size(), 3):
				for k in range(3):
					var v := poly[tris[i + k]]
					st.add_vertex(Vector3(v.x, h, v.y))
	if skipped > 0:
		print("Edificios com forma estranha: ", skipped)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


func _poly_area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in range(poly.size()):
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		s += a.x * b.y - b.x * a.y
	return s / 2.0


func _make_building_material() -> ShaderMaterial:
	return _shader_mat("""
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex_plaster : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_roof : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;
uniform sampler2D fac1 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fac2 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fac3 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fac4 : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_modern = false;
uniform sampler2D tex_wall_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_roof_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_concrete : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_azul : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_verde : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_azul = false;
uniform sampler2D fac_photo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_fphoto = false;
uniform vec2 fphoto_size = vec2(6.6, 4.2);   // metros que a imagem cobre (largura, altura)
uniform sampler2D fac_azulejo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_fazul = false;
uniform sampler2D tex_porta : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_porta = false;
uniform bool has_relief = false;
varying vec3 wpos;
varying vec3 wnorm;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float ry = wpos.y - UV.x;   // altura acima do chao (predios em encostas)
	vec3 base = COLOR.rgb;
	float style = COLOR.a;
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float closeby = 1.0 - smoothstep(20.0, 70.0, dist);
	float wall = step(abs(wnorm.y), 0.5);
	float along = dot(wpos.xz, vec2(-wnorm.z, wnorm.x));
	// cada predio tem as suas medidas (largura das janelas, altura dos andares): nada de predios iguais
	float hb = hash(base.rg * 7.31 + vec2(base.b * 3.7, base.r * 1.3));
	float bay = mix(2.5, 3.9, hb);
	float floor_h = mix(2.9, 3.9, fract(hb * 7.13));
	float wx0 = mix(0.22, 0.36, fract(hb * 13.7));
	float wy1 = mix(0.74, 0.88, fract(hb * 5.31));
	vec2 cell = vec2(floor(along / bay), floor(ry / floor_h));
	float fx = fract(along / bay);
	float fy = fract(ry / floor_h);
	float ground = 1.0 - step(floor_h, ry);
	float h = hash(cell + floor(wpos.xz * 0.02) * 7.0);
	vec3 stone = vec3(0.86, 0.84, 0.78);

	// Fachada: azulejos (azul e branco) num predio em cada seis
	vec3 c = base;
	if (style > 0.2 && style < 0.5) {
		vec2 tp = vec2(along, ry) / 0.14;
		vec2 tf = fract(tp);
		float motif = step(0.62, abs(sin(tf.x * 3.1416) * sin(tf.y * 3.1416))) + step(0.85, max(abs(tf.x - 0.5), abs(tf.y - 0.5)) * 2.0);
		vec3 tiles = mix(vec3(0.90, 0.91, 0.93), vec3(0.18, 0.32, 0.62), clamp(motif, 0.0, 1.0));
		c = mix(vec3(0.62, 0.68, 0.80), tiles, closeby);
		// azulejos desenhados (azul e branco, ou verdes vidrados): 14 cm cada, 4 por imagem
		if (has_azul) {
			vec2 auv = vec2(along, ry) / 0.56;
			c = (fract(hb * 3.7) > 0.55) ? texture(tex_verde, auv).rgb : texture(tex_azul, auv).rgb;
		}
	}
	// reboco real (Poly Haven): so o claro/escuro, a cor e a do predio
	if (has_tex) {
		vec3 pl = texture(tex_plaster, vec2(along, ry) / 2.5).rgb;
		float lum = dot(pl, vec3(0.299, 0.587, 0.114));
		c *= clamp(lum / 0.70, 0.65, 1.2);
	}
	// sujidade: escorridos verticais e mais escuro junto ao chao
	float streak = vnoise(vec2(along * 2.5, ry * 0.12));
	c *= 0.9 + 0.12 * streak;
	c *= 0.75 + 0.25 * smoothstep(0.0, 2.5, ry);

	// Janelas altas (pombalinas) com moldura de pedra e sombra no topo
	float win = step(wx0, fx) * step(fx, 1.0 - wx0) * step(0.16, fy) * step(fy, wy1);
	float frame = step(wx0 - 0.05, fx) * step(fx, 1.05 - wx0) * step(0.11, fy) * step(fy, wy1 + 0.05) - win;
	float cornice = step(0.955, fy);
	float shop = step(0.12, fx) * step(fx, 0.88) * step(fy, 0.78);
	float signb = step(0.12, fx) * step(fx, 0.88) * step(0.80, fy) * step(fy, 0.93);

	// Vidro: interior escuro + reflexo do ceu (mais forte de lado, como na realidade)
	vec3 V = normalize(CAMERA_POSITION_WORLD - wpos);
	float fres = pow(1.0 - clamp(abs(dot(V, wnorm)), 0.0, 1.0), 2.0);
	vec3 inside_col = mix(vec3(0.04, 0.045, 0.05), vec3(0.16, 0.14, 0.11), h);
	vec3 glass = mix(inside_col, vec3(0.55, 0.66, 0.80), 0.25 + 0.6 * fres);
	float win_y = (fy - 0.16) / 0.68;
	glass *= 1.0 - 0.45 * smoothstep(0.82, 1.0, win_y);   // sombra da padieira
	vec3 shutter = vec3(0.16, 0.30, 0.22);

	if (ground > 0.5) {
		c = mix(stone * 0.9, c, 0.2);
		// porta antiga de madeira (Gemini) numa em cada tres "lojas" do res-do-chao
		float is_door = (has_porta && hash(cell + 11.0) < 0.33) ? 1.0 : 0.0;
		shop *= 1.0 - is_door;
		signb *= 1.0 - is_door;
		vec3 shop_glass = mix(vec3(0.03, 0.035, 0.04), vec3(0.45, 0.55, 0.68), 0.15 + 0.5 * fres);
		c = mix(c, shop_glass, shop * wall);
		vec3 sign_col = vec3(hash(cell + 3.0), hash(cell + 5.0), hash(cell + 9.0)) * 0.6 + 0.2;
		c = mix(c, sign_col, signb * wall * step(0.5, h));
		if (is_door > 0.5) {
			float door = step(0.3, fx) * step(fx, 0.7) * step(fy, 0.86);
			vec3 dc = texture(tex_porta, vec2((fx - 0.3) / 0.4, 1.0 - fy / 0.86)).rgb;
			c = mix(c, dc, door * wall);
		}
	} else {
		c = mix(c, stone, max(frame, cornice) * wall);
		vec3 w = (h > 0.85) ? shutter : glass;
		c = mix(c, w, win * wall);
		// varandas de ferro forjado em baixo das janelas
		if (style > 0.5 || h > 0.7) {
			float rail_zone = step(0.24, fx) * step(fx, 0.76) * step(0.16, fy) * step(fy, 0.42);
			float bars = step(0.55, fract(along * 14.0)) * closeby;
			float top_bar = step(0.39, fy) * step(fy, 0.42);
			float iron = rail_zone * max(bars * 0.85, top_bar);
			c = mix(c, vec3(0.05, 0.06, 0.06), iron * wall);
		}
	}
	// Fachada fotografica (Gemini): pombalina na Baixa, anos 70 em Chelas/Olivais. So nos predios
	// simples e de varandas, acima do res-do-chao; a cor do predio tinge um pouco a imagem.
	if (has_fphoto && ground < 0.5 && (style < 0.2 || (style > 0.5 && style < 0.9))) {
		vec2 puv = vec2(along / fphoto_size.x, -(ry - floor_h) / fphoto_size.y);
		vec3 pc = texture(fac_photo, puv).rgb;
		float pl = dot(pc, vec3(0.299, 0.587, 0.114));
		vec3 tinted = pl * base * 1.7;
		pc = mix(pc, tinted, 0.35 * step(0.25, pl) * (1.0 - step(0.85, pl)));
		c = mix(c, pc, wall);
	}
	// Predios de azulejo: fachada fotografica de azulejos azuis com janelas verdes (Gemini), 1 andar por imagem
	if (has_fazul && ground < 0.5 && style > 0.2 && style < 0.5) {
		vec2 zuv = vec2(along / 7.0, -(ry - floor_h) / 4.1);
		c = mix(c, texture(fac_azulejo, zuv).rgb, wall);
	}
	// Predios modernos altos (estilo 0.95): fachada fotografica (ambientCG) por cima do res-do-chao
	float modern = step(0.9, style);
	if (modern > 0.5 && has_modern && ground < 0.5) {
		float pick = hash(base.rg * 13.1 + base.b * 7.7);
		vec2 fuv = vec2(along, -ry) / 18.0;
		vec3 fc;
		if (pick < 0.25) { fc = texture(fac1, fuv).rgb; }
		else if (pick < 0.5) { fc = texture(fac2, fuv).rgb; }
		else if (pick < 0.75) { fc = texture(fac3, fuv).rgb; }
		else { fc = texture(fac4, vec2(along, -ry) / 24.0).rgb; }
		// vidros escuros refletem o ceu quando vistos de lado
		float dark_glass = 1.0 - smoothstep(0.15, 0.45, dot(fc, vec3(0.333)));
		fc = mix(fc, vec3(0.55, 0.66, 0.80), dark_glass * fres * 0.7);
		c = mix(c, fc, wall);
	}
	// Telhados de telha (terracota), com fiadas
	float roof = 1.0 - wall;
	vec3 tile = vec3(0.60, 0.29, 0.19) * (0.82 + 0.18 * step(0.5, fract(wpos.x * 2.5 + wpos.z * 0.3)));
	tile *= 0.85 + 0.25 * hash(floor(wpos.xz * 0.05));
	tile *= 0.9 + 0.1 * step(0.5, fract(ry * 4.0));
	if (has_tex) {
		tile = texture(tex_roof, wpos.xz / 3.0 + vec2(0.0, ry / 3.0)).rgb * (0.8 + 0.35 * hash(floor(wpos.xz * 0.05)));
	}
	if (modern > 0.5) {
		tile = vec3(0.52, 0.52, 0.5) * (0.9 + 0.1 * vnoise(wpos.xz * 0.5));   // terraco de cimento
	}
	c = mix(c, tile, roof);
	ALBEDO = c;
	// relevo: reboco irregular nas paredes (menos no vidro) e telhas nos telhados
	if (has_relief) {
		float near_f = 1.0 - smoothstep(25.0, 80.0, dist);
		vec3 tng = vec3(-wnorm.z, 0.0, wnorm.x);
		vec3 wn2 = wnorm;
		if (wall > 0.5) {
			vec3 tn = texture(tex_wall_nrm, vec2(along, ry) / 2.0).rgb * 2.0 - 1.0;
			float k = near_f * (1.0 - win) * 0.9;
			wn2 = normalize(wnorm + (tng * tn.x + vec3(0.0, 1.0, 0.0) * tn.y) * k);
		} else if (modern < 0.5) {
			vec3 tn = texture(tex_roof_nrm, wpos.xz / 2.5).rgb * 2.0 - 1.0;
			wn2 = normalize(wnorm + vec3(tn.x, 0.0, -tn.y) * near_f);
		}
		if (!FRONT_FACING) { wn2 = -wn2; }   // paredes desenhadas "do avesso"
		NORMAL = normalize((VIEW_MATRIX * vec4(wn2, 0.0)).xyz);
	}
	float glassy = (ground > 0.5) ? shop * wall : win * wall * step(h, 0.85);
	ROUGHNESS = mix(0.88, 0.08, glassy);
	METALLIC = 0.4 * glassy;
}
""")


# ================================================================ ceu, sol, nevoeiro

func _add_light_and_environment() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, -35.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 90.0
	# sombras "coladas" aos objetos (com os valores de origem a sombra do carro aparecia afastada,
	# como se o carro estivesse a voar)
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 0.8
	sun.shadow_blur = 1.2
	sun.add_to_group("sun")
	add_child(sun)

	# Nuvens: uma textura de ruido pintada no ceu
	var fnl := FastNoiseLite.new()
	fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fnl.frequency = 0.006
	fnl.fractal_octaves = 5
	var clouds := NoiseTexture2D.new()
	clouds.width = 1024
	clouds.height = 512
	clouds.seamless = true
	clouds.noise = fnl
	var ramp := Gradient.new()
	ramp.set_offset(0, 0.48)
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	ramp.set_offset(1, 0.78)
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.95))
	clouds.color_ramp = ramp

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.20, 0.42, 0.78)
	sky_mat.sky_horizon_color = Color(0.70, 0.80, 0.90)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.70, 0.78, 0.84)
	sky_mat.ground_bottom_color = Color(0.40, 0.44, 0.45)
	sky_mat.sun_angle_max = 25.0
	sky_mat.sky_cover = clouds
	sky_mat.sky_cover_modulate = Color(1.0, 1.0, 1.0, 0.85)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	# Ceu fotografico real (HDR do Poly Haven), se a pasta texturas existir.
	var hdr_path := "res://texturas/ceu.hdr"
	if FileAccess.file_exists(hdr_path):
		var img := Image.load_from_file(hdr_path)
		if img != null and not img.is_empty():
			var pano := PanoramaSkyMaterial.new()
			pano.panorama = ImageTexture.create_from_image(img)
			pano.energy_multiplier = 1.0
			sky.sky_material = pano
			print("Ceu real: sim")

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.80, 0.88)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.2
	env.glow_enabled = false
	env.glow_intensity = 0.4
	env.glow_bloom = 0.05
	if CarMesh.toon_on():
		# ESTILO ANIME: ceu desenhado (azul vivo, nuvens de contorno nitido), cores mais vivas,
		# sombras mais claras (nada de pretos), luz quente de fim de tarde.
		ramp.set_offset(0, 0.56)
		ramp.set_offset(1, 0.60)
		ramp.set_color(1, Color(1.0, 1.0, 1.0, 1.0))
		sky_mat.sky_top_color = Color(0.16, 0.45, 0.92)
		sky_mat.sky_horizon_color = Color(0.72, 0.88, 1.0)
		sky_mat.ground_horizon_color = Color(0.72, 0.88, 1.0)
		sky_mat.sky_cover_modulate = Color(1.0, 1.0, 1.0, 1.0)
		sky.sky_material = sky_mat
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 1.1
		env.ambient_light_energy = 1.05
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.35
		env.adjustment_contrast = 1.06
		env.fog_light_color = Color(0.75, 0.87, 1.0)
		sun.light_color = Color(1.0, 0.93, 0.82)
		sun.shadow_blur = 0.4
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


# ================================================================ arvores, candeeiros, pilaretes

var _bgrid: Dictionary = {}       # grelha de 40 m -> indices dos edificios (para ser rapido)
var _bgrid_boxes: Array = []


func _inside_building(pos: Vector2, polys: Array, boxes: Array) -> bool:
	if not is_same(_bgrid_boxes, boxes):
		_bgrid.clear()
		_bgrid_boxes = boxes
		for i in range(boxes.size()):
			var r: Rect2 = boxes[i]
			for gx in range(floori(r.position.x / 40.0), floori(r.end.x / 40.0) + 1):
				for gz in range(floori(r.position.y / 40.0), floori(r.end.y / 40.0) + 1):
					var key := Vector2i(gx, gz)
					if not _bgrid.has(key):
						_bgrid[key] = []
					_bgrid[key].append(i)
	for i in _bgrid.get(Vector2i(floori(pos.x / 40.0), floori(pos.y / 40.0)), []):
		var r: Rect2 = boxes[int(i)]
		if r.has_point(pos) and Geometry2D.is_point_in_polygon(pos, polys[int(i)]):
			return true
	return false


func _building_boxes(buildings: Array) -> Array:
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
	return [polys, boxes]


## Sem arvores reais no mapa: poe arvores ao longo das ruas.
func _add_trees(roads: Array, buildings: Array) -> void:
	var pb := _building_boxes(buildings)
	var spots: Array = []
	var side := 1.0
	for road in roads:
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
				if not _inside_building(spot, pb[0], pb[1]):
					spots.append(spot)
				s += 24.0
			carry = s - seg
	if spots.size() > 1800:
		spots.resize(1800)
	_add_tree_meshes(spots)


## Copa "fofa": varias bolas deformadas juntas numa so malha.
func _crown_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blobs: Array[Vector4] = [Vector4(0.0, 0.0, 0.0, 1.6), Vector4(0.9, -0.2, 0.3, 1.1),
		Vector4(-0.7, 0.1, -0.6, 1.15), Vector4(-0.2, 0.7, 0.5, 1.0), Vector4(0.4, 0.4, -0.8, 0.95)]
	var sphere := SphereMesh.new()
	sphere.radial_segments = 8
	sphere.rings = 5
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for bl in blobs:
		var c := Vector3(bl.x, bl.y, bl.z)
		for i in range(0, idx.size(), 3):
			for k in [0, 1, 2]:
				var v: Vector3 = verts[idx[i + k]] * 2.0 * bl.w
				var bump := 1.0 + 0.12 * sin(v.x * 5.0 + v.y * 3.0) * cos(v.z * 4.0)
				st.add_vertex(c + v * bump)
	st.generate_normals()
	return st.commit()


## Arvores nas posicoes dadas (Vector2 ou [x, z]). Algumas sao jacarandas (roxas).
func _add_tree_meshes(spots: Array) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.11
	trunk.bottom_radius = 0.2
	trunk.height = 3.0
	trunk.radial_segments = 6
	trunk.rings = 1
	var crown := _crown_mesh()
	var trunk_t: Array[Transform3D] = []
	var crown_t: Array[Transform3D] = []
	var crown_c: Array[Color] = []
	for item in spots:
		var sp := Vector2.ZERO
		var sc := 1.0
		if item is Vector2:
			sp = item
			sc = rng_scale(sp)
		else:
			sp = Vector2(float(item[0]), float(item[1]))
			sc = rng_scale(sp)
			var arr_item: Array = item
			if arr_item.size() >= 3:
				# altura real medida pelo laser da DGT (a arvore "normal" tem ~7,5 m)
				sc = clampf(float(arr_item[2]) / 7.5, 0.4, 3.5)
		var rot := Basis(Vector3.UP, sp.x * 0.37 + sp.y * 0.11)
		var bs := rot.scaled(Vector3(sc, sc, sc))
		var gy: float = ter.h(sp.x, sp.y)
		trunk_t.append(Transform3D(bs, Vector3(sp.x, gy + road_height - 0.1 + 1.5 * sc, sp.y)))
		crown_t.append(Transform3D(bs, Vector3(sp.x, gy + road_height - 0.1 + 4.3 * sc, sp.y)))
		var r := absf(sin(sp.x * 3.17 + sp.y * 1.71))
		if r < 0.12:
			crown_c.append(Color(0.55, 0.42, 0.78))   # jacaranda
		else:
			crown_c.append(Color(0.20 + 0.12 * r, 0.38 + 0.12 * r, 0.16))
	var bark := _make_material(Color(0.30, 0.22, 0.15))
	bark.cull_mode = BaseMaterial3D.CULL_BACK
	var leaves := StandardMaterial3D.new()
	leaves.vertex_color_use_as_albedo = true
	leaves.roughness = 0.95
	_add_multimesh_chunked(trunk, bark, trunk_t, [])
	_add_multimesh_chunked(crown, leaves, crown_t, crown_c)
	print("Arvores: ", trunk_t.size())


## Candeeiros de rua (estilo Lisboa: poste verde-escuro com lanterna).
func _add_lamps(roads: Array, buildings: Array) -> void:
	var pb := _building_boxes(buildings)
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
				if on_asphalt(spot, 0.3):
					pass   # cairia em cima de outra rua
				elif not _inside_building(spot, pb[0], pb[1]) and obj != null and bool(obj.call("has", "candeeiro")):
					# candeeiro real: braco virado para a estrada
					obj.call("add_lamp", Vector3(spot.x, walk_y(Vector2(spot.x, spot.y)), spot.y), -nrm * side)
					pole_t.append(Transform3D())
					head_t.append(Transform3D())
				elif not _inside_building(spot, pb[0], pb[1]):
					var gy: float = ter.h(spot.x, spot.y)
					pole_t.append(Transform3D(Basis(), Vector3(spot.x, gy + road_height + 2.2, spot.y)))
					var hp := spot - nrm * side * 0.5
					var yaw := atan2(nrm.x * side, nrm.y * side)
					head_t.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(hp.x, gy + road_height + 4.4, hp.y)))
				side = -side
				s += 60.0 if (obj != null and bool(obj.call("has", "candeeiro"))) else 30.0
			carry = s - seg
	if obj != null and bool(obj.call("has", "candeeiro")):
		print("Candeeiros (modelo real): ", pole_t.size())
		return
	if pole_t.size() > 1500:
		pole_t.resize(1500)
		head_t.resize(1500)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.09
	pole.height = 4.4
	pole.radial_segments = 8
	pole.rings = 1
	var head := BoxMesh.new()
	head.size = Vector3(0.35, 0.22, 1.1)
	var pole_mat := _make_material(Color(0.10, 0.14, 0.12))
	pole_mat.metallic = 0.4
	_add_multimesh_chunked(pole, pole_mat, pole_t, [])
	var lamp_mat := _make_material(Color(1.0, 0.92, 0.7))
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.9, 0.65)
	lamp_mat.emission_energy_multiplier = 0.6
	_add_multimesh_chunked(head, lamp_mat, head_t, [])
	print("Candeeiros: ", pole_t.size())


## Pilaretes junto as passadeiras (impedem o estacionamento, tipicos de Lisboa).
func _add_bollards() -> void:
	if bollard_spots.is_empty():
		return
	var m := CylinderMesh.new()
	m.top_radius = 0.07
	m.bottom_radius = 0.08
	m.height = 0.9
	m.radial_segments = 8
	m.rings = 1
	var mat := _make_material(Color(0.08, 0.11, 0.09))
	mat.metallic = 0.3
	mat.roughness = 0.5
	_add_multimesh_chunked(m, mat, bollard_spots, [])
	print("Pilaretes: ", bollard_spots.size())


func rng_scale(p: Vector2) -> float:
	# Tamanho "aleatorio" mas estavel, derivado da posicao.
	return 0.8 + 0.5 * absf(sin(p.x * 12.9898 + p.y * 78.233))


## Muitas copias do mesmo objeto, separadas por blocos (so os blocos perto sao desenhados).
func _add_multimesh_chunked(mesh: Mesh, mat: Material, transforms: Array[Transform3D], colors: Array, shadows: bool = true, view_dist: float = 350.0, group: String = "chunk") -> void:
	var groups: Dictionary = {}
	for i in range(transforms.size()):
		var o := transforms[i].origin
		var key := Vector2i(floori(o.x / CHUNK), floori(o.z / CHUNK))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(i)
	for key in groups.keys():
		var ids: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = not colors.is_empty()
		mm.mesh = mesh
		mm.instance_count = ids.size()
		for j in range(ids.size()):
			mm.set_instance_transform(j, transforms[int(ids[j])])
			if mm.use_colors:
				mm.set_instance_color(j, colors[int(ids[j])])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.visibility_range_end = view_dist
		if not shadows:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.add_to_group(group)   # "chunk_obj": a qualidade (tecla F) nao lhes aumenta a distancia
		add_child(mmi)


func _add_fly_camera() -> void:
	var cam := Camera3D.new()
	cam.set_script(load("res://fly_camera.gd"))
	add_child(cam)
	cam.make_current()


## Monumentos e fontes (posicoes reais), com o tamanho de cada tipo:
## coluna/obelisco (ex.: D. Pedro IV no Rossio), estatua grande (ex.: D. Jose I),
## estatua de tamanho real (ex.: Fernando Pessoa), busto e chafariz.
func _add_monuments(mons: Array) -> void:
	var stone := _make_material(Color(0.86, 0.84, 0.78))
	var bronze := _make_material(Color(0.25, 0.30, 0.26))
	bronze.metallic = 0.6
	var water := _make_material(Color(0.25, 0.45, 0.55))
	for mo in mons:
		var mx := float(mo["pos"][0])
		var mz := float(mo["pos"][1])
		var p := Vector3(mx, walk_y(Vector2(mx, mz)), mz)
		var kind := str(mo["kind"])
		var h: float = float(mo.get("height", 0.0))
		match kind:
			"fountain":
				if obj != null and bool(obj.call("has", "chafariz")):
					obj.call("add", "chafariz", Transform3D(Basis(Vector3.UP, mx * 0.37), p))
					continue
				_prim(_cyl_mesh(3.5, 0.7), p + Vector3(0.0, 0.35, 0.0), stone)
				_prim(_cyl_mesh(3.1, 0.1), p + Vector3(0.0, 0.66, 0.0), water)
				_prim(_cyl_mesh(0.5, 2.6), p + Vector3(0.0, 1.3, 0.0), stone)
				_prim(_cyl_mesh(1.2, 0.3), p + Vector3(0.0, 2.6, 0.0), stone)
			"column":
				if h <= 0.0:
					h = 27.0
				_prim(_box_mesh(Vector3(5.0, 4.0, 5.0)), p + Vector3(0.0, 2.0, 0.0), stone)
				_prim(_cyl_mesh(1.0, h - 7.0), p + Vector3(0.0, 4.0 + (h - 7.0) / 2.0, 0.0), stone)
				_prim(_box_mesh(Vector3(1.0, 3.0, 1.0)), p + Vector3(0.0, h - 1.5, 0.0), bronze)
			"statue_big":
				if h <= 0.0:
					h = 12.0
				_prim(_box_mesh(Vector3(6.0, 2.0, 8.0)), p + Vector3(0.0, 1.0, 0.0), stone)
				_prim(_box_mesh(Vector3(3.5, h - 6.0, 5.0)), p + Vector3(0.0, 2.0 + (h - 6.0) / 2.0, 0.0), stone)
				_prim(_box_mesh(Vector3(1.6, 4.0, 3.6)), p + Vector3(0.0, h - 2.0, 0.0), bronze)
			"bust":
				_prim(_box_mesh(Vector3(0.7, 1.6, 0.7)), p + Vector3(0.0, 0.8, 0.0), stone)
				_prim(_box_mesh(Vector3(0.5, 0.7, 0.4)), p + Vector3(0.0, 1.95, 0.0), bronze)
			_:
				_prim(_box_mesh(Vector3(1.2, 1.2, 1.2)), p + Vector3(0.0, 0.6, 0.0), stone)
				_prim(_box_mesh(Vector3(0.6, 1.8, 0.4)), p + Vector3(0.0, 2.1, 0.0), bronze)
	if not mons.is_empty():
		print("Monumentos: ", mons.size())


func _prim(mesh: Mesh, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	add_child(mi)


func _cyl_mesh(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = maxf(h, 0.1)
	return m


func _box_mesh(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(size.x, maxf(size.y, 0.1), size.z)
	return m


func _spawn_car(data: Dictionary, choice: Dictionary) -> void:
	var roads: Array = data["roads"]
	# Comeca no ponto escolhido no menu (ou perto do Rossio / centro do mapa), numa rua a direito.
	var target := Vector2.ZERO
	var chosen_start: Vector2 = choice.get("start", Vector2.ZERO)
	for pl in ([] if chosen_start != Vector2.ZERO else data.get("places", [])):
		var nm := str(pl["name"]).to_lower()
		if nm.contains("rossio") or nm.contains("pedro iv") or nm.contains("figueira"):
			target = Vector2(float(pl["pos"][0]), float(pl["pos"][1]))
			break
	var best_d := INF
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var best_road: Dictionary = {}
	for road in roads:
		var hw := str(road.get("highway", ""))
		if hw == "service" or hw.ends_with("_link"):
			continue
		var pts: Array = road["points"]
		for i in range(pts.size() - 1):
			var p0 := Vector2(pts[i][0], pts[i][1])
			var p1 := Vector2(pts[i + 1][0], pts[i + 1][1])
			if p0.distance_to(p1) < 15.0:
				continue
			var d := p0.distance_to(target)
			if d < best_d:
				best_d = d
				a = p0
				b = p1
				best_road = road
	if chosen_start != Vector2.ZERO:
		target = chosen_start
		best_d = INF
		for road in roads:
			var hw2 := str(road.get("highway", ""))
			if hw2.ends_with("_link"):
				continue
			var pts2: Array = road["points"]
			for i in range(pts2.size() - 1):
				var q0 := Vector2(pts2[i][0], pts2[i][1])
				var q1 := Vector2(pts2[i + 1][0], pts2[i + 1][1])
				if q0.distance_to(q1) < 10.0:
					continue
				var d2 := Geometry2D.get_closest_point_to_segment(target, q0, q1).distance_to(target)
				if d2 < best_d:
					best_d = d2
					a = q0
					b = q1
					best_road = road
	if best_road.is_empty():
		_add_fly_camera()
		return
	var dir := (b - a).normalized()
	# Nas ruas de dois sentidos, comeca na faixa da direita.
	var lane := 0.0
	if not bool(best_road.get("oneway", false)):
		lane = float(best_road["width"]) / 4.0
	var car := CharacterBody3D.new()
	car.set_script(load("res://car.gd"))
	car.set("ground_y", road_height)
	add_child(car)
	# Comeca um pouco depois do inicio da rua, virado para a frente.
	var start := a + dir * 5.0 + Vector2(-dir.y, dir.x) * lane
	car.set("terrain", ter)
	car.position = Vector3(start.x, road_height + ter.h(start.x, start.y), start.y)
	car.rotation.y = atan2(-dir.x, -dir.y)
	# Instrutor: percurso, instrucoes no ecra e velocimetro.
	guide = CanvasLayer.new()
	guide.set_script(load("res://route_guide.gd"))
	add_child(guide)
	guide.set("map_data", data)
	guide.set("terrain", ter)
	guide.set("route_mode", str(choice.get("mode", "aleatorio")))
	guide.set("start_point", choice.get("start", Vector2.ZERO))
	guide.set("start_label", str(choice.get("start_label", "")))
	guide.set("dest_point", choice.get("dest", Vector2.ZERO))
	guide.set("dest_label", str(choice.get("dest_label", "")))
	guide.call("setup", car, roads, road_height, self)
	car.set("guide", guide)
	player = car
