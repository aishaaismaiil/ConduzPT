extends Node3D
## Objetos de rua reais descarregados (pasta res://objetos), reconhecidos pelo nome do ficheiro:
##   trotinete / scooter ............ trotinetes junto as lojas e cafes
##   motorcycle / mota / moto ....... motas estacionadas nos lugares vazios das ruas
##   trash / lixo / ecoponto / bin .. caixotes e ecopontos nos passeios
##   mail / correio / ctt ........... marcos do correio (junto aos correios e espalhados)
##   streetlamp / candeeiro / lamp .. substitui os candeeiros feitos por codigo
##   pedestrian_traffic_light ....... semaforos de peoes nas passadeiras com semaforos
##   manhole / tampa / esgoto ....... tampas de esgoto no asfalto
##   chafariz / fountain ............ substitui os chafarizes feitos por codigo
##   banco / bench .................. bancos de jardim nos passeios das ruas calmas
##   floreira / planter / vaso ...... floreiras encostadas as lojas
##   esplanada / cafe_table / mesa .. mesa com cadeiras a porta dos cafes e restaurantes
##   quiosque / kiosk ............... quiosques de jornais em algumas esquinas com lojas
##   bicicleta / bicycle / bike ..... bicicletas encostadas as lojas
##   papeleira / litter ............. papeleiras pequenas nos passeios
## (Feitos por ti com IA? Ver "MODELOS_LEIA-ME.md": Gemini -> imagem -> site de 3D -> .glb.)
## Cada modelo e "achatado" numa so malha com o tamanho real e desenhado com MultiMesh por bloco.

const CarMesh := preload("res://car_mesh.gd")

# tipo -> [palavras no nome do ficheiro, tamanho (m), medir pela altura?]
const KINDS: Dictionary = {
	"trotinete": [["trotinete", "scooter"], 1.15, true],
	"mota": [["motorcycle", "motorbike", "mota", "moto"], 2.1, false],
	"papeleira": [["papeleira", "litter"], 0.95, true],
	"lixo": [["trash", "lixo", "ecoponto", "bin", "garbage"], 1.15, true],
	"correio": [["mail", "correio", "ctt", "postbox"], 1.25, true],
	"candeeiro": [["streetlamp", "street_lamp", "candeeiro", "lamp"], 4.6, true],
	"semaforo_peoes": [["pedestrian_traffic_light", "semaforo_peoes", "pedestrian"], 3.0, true],
	"tampa": [["manhole", "tampa", "esgoto"], 0.7, false],
	"chafariz": [["chafariz", "fountain"], 6.0, false],
	"banco": [["banco", "bench"], 1.5, false],
	"floreira": [["floreira", "planter", "vaso", "flowerpot", "flower_pot"], 1.0, false],
	"esplanada": [["esplanada", "cafe_table", "mesa", "table"], 1.9, false],
	"quiosque": [["quiosque", "kiosk"], 3.0, true],
	"bicicleta": [["bicicleta", "bicycle", "bike"], 1.75, false],
}

# Maximo de triangulos por tipo: estes objetos aparecem centenas/milhares de vezes na cidade,
# por isso um modelo muito detalhado deixava o jogo parado (a placa grafica nao aguenta).
const MAX_TRIS: Dictionary = {
	"candeeiro": 16000, "lixo": 5000, "correio": 4000, "trotinete": 6000, "mota": 15000,
	"semaforo_peoes": 4000, "tampa": 800, "chafariz": 60000, "banco": 6000,
	"papeleira": 3000, "floreira": 9000, "esplanada": 12000, "quiosque": 20000, "bicicleta": 10000,
}

var meshes: Dictionary = {}       # tipo -> ArrayMesh
var places: Dictionary = {}       # tipo -> Array[Transform3D]
var lamp_pole_x: float = 0.0      # onde fica o poste do candeeiro (o braco fica do outro lado)


func load_models() -> void:
	# os teus modelos (pasta objetos) e os modelos gratis CC0 que vem com o jogo (pasta modelos_extra,
	# do Poly Haven). Se houver o mesmo tipo nas duas, ganha o teu.
	var files: Array = []
	for base in ["res://objetos", "res://modelos_extra"]:
		var dir := DirAccess.open(base)
		if dir == null:
			continue
		for f in dir.get_files():
			files.append(base + "/" + f)
		for sub in dir.get_directories():
			var d2 := DirAccess.open(base + "/" + sub)
			if d2 != null:
				for f2 in d2.get_files():
					files.append(base + "/" + sub + "/" + f2)
	if files.is_empty():
		print("Objetos: 0 (cria a pasta 'objetos' e poe la modelos .glb)")
		return
	var found: Array = []
	for path in files:
		var low := str(path).to_lower()
		if not (low.ends_with(".glb") or low.ends_with(".gltf") or low.ends_with(".fbx")):
			continue
		var kind := _kind_of(low.get_file())
		if kind == "" or meshes.has(kind):
			continue
		var info: Array = KINDS[kind]
		print("Objetos: a preparar ", low.get_file(), " ...")
		var mesh: ArrayMesh = CarMesh.flatten_cached(str(path), float(info[1]), bool(info[2]), low.contains("inverter"), int(MAX_TRIS.get(kind, 8000)))
		if mesh == null:
			print("Objetos: '", low.get_file(), "' e pesado demais para aparecer milhares de vezes. Usa-se o desenho por codigo.")
			continue
		meshes[kind] = mesh
		var empty: Array[Transform3D] = []
		places[kind] = empty
		found.append(kind)
		if kind == "candeeiro":
			_measure_lamp(mesh)
	print("Objetos reais: ", found)


func _kind_of(fname: String) -> String:
	for kind in KINDS.keys():
		var info: Array = KINDS[kind]
		for word in info[0]:
			if fname.contains(str(word)):
				return str(kind)
	return ""


## O poste do candeeiro e a parte de baixo; o braco fica para o outro lado.
func _measure_lamp(mesh: ArrayMesh) -> void:
	var faces := mesh.get_faces()
	var sum := 0.0
	var n := 0
	for v in faces:
		if v.y < 1.5:
			sum += v.x
			n += 1
	lamp_pole_x = sum / float(maxi(n, 1))


func has(kind: String) -> bool:
	return meshes.has(kind)


func add(kind: String, xf: Transform3D) -> void:
	if not meshes.has(kind):
		return
	var arr: Array = places[kind]
	arr.append(xf)


## Candeeiro num ponto do passeio, com o braco virado para a estrada (direcao "to_road").
func add_lamp(spot: Vector3, to_road: Vector2) -> void:
	if not meshes.has("candeeiro"):
		return
	var arm := -signf(lamp_pole_x) if absf(lamp_pole_x) > 0.05 else 1.0
	var d := to_road * arm
	var a := atan2(-d.y, d.x)   # o eixo X do modelo fica a apontar para "d"
	var bas := Basis(Vector3.UP, a)
	var xf := Transform3D(bas, spot) * Transform3D(Basis(), Vector3(-lamp_pole_x, 0.0, 0.0))
	add("candeeiro", xf)


func build(loader: Node) -> void:
	var counts := {}
	for kind in meshes.keys():
		var arr: Array[Transform3D] = []
		arr.assign(places[kind])
		if arr.is_empty():
			continue
		# os candeeiros veem-se de mais longe (sao altos); o resto so perto
		var dist := 170.0 if kind == "candeeiro" else 120.0
		loader.call("_add_multimesh_chunked", meshes[kind], null, arr, [], false, dist, "chunk_obj")
		counts[kind] = arr.size()
	if not counts.is_empty():
		print("Objetos na cidade: ", counts)
