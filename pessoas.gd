extends Node3D
## Peoes a andar nos passeios, com modelos 3D reais postos na pasta res://pessoas/
## (ficheiros .glb, .gltf ou .fbx: por exemplo personagens do Mixamo, ou pessoas criadas no
## MakeHuman e animadas no Mixamo). Sem modelos na pasta, nao aparece ninguem.
## Se atropelares alguem: infracao muito grave (multa e pontos), como na vida real.

@export var count: int = 16

const CarMesh := preload("res://car_mesh.gd")

var guide: Node
var player: Node3D
var models: Array = []           # PackedScene
var peds: Array = []             # {node, a, b, t, side, speed, half}
var rng := RandomNumberGenerator.new()
var hit_cooldown: float = 0.0
var anim_reported := false


func setup(g: Node, p: Node3D) -> void:
	guide = g
	player = p
	rng.randomize()
	var dir := DirAccess.open("res://pessoas")
	if dir == null:
		print("Pessoas: 0 (cria a pasta 'pessoas' e poe la modelos .glb ou .fbx)")
		return
	for f in dir.get_files():
		var fl := f.to_lower()
		if fl.ends_with(".glb") or fl.ends_with(".gltf") or fl.ends_with(".fbx"):
			var res = load("res://pessoas/" + f)
			if res is PackedScene:
				# So serve se tiver animacao de andar (senao fica de bracos abertos, em "T")
				var test: Node = (res as PackedScene).instantiate()
				var ap := _find_anim(test)
				var has_walk := false
				if ap != null:
					for nm in ap.get_animation_list():
						if str(nm).to_lower() != "reset":
							has_walk = true
				test.free()
				if has_walk:
					models.append(res)
				else:
					print("Pessoas: '", f, "' nao tem animacao de andar (descarrega do separador Animations do Mixamo, com 'In Place'). Ignorado.")
	if models.is_empty():
		print("Pessoas: 0 (a pasta 'pessoas' nao tem modelos .glb ou .fbx)")
		return
	for i in range(count):
		var pd := {}
		peds.append(pd)
		_spawn(pd)
	print("Pessoas: ", peds.size(), " a andar (", models.size(), " modelos diferentes)")


func _gh(p: Vector2) -> float:
	var ter = guide.get("terrain")
	if ter != null and bool(ter.get("ok")):
		return float(ter.h2(p))
	return 0.0


## Procura o AnimationPlayer do modelo e poe a animacao de andar em repeticao.
func _start_walk(n: Node) -> void:
	var ap := _find_anim(n)
	if ap == null:
		return
	# Escolhe a animacao mais comprida (os ficheiros do Mixamo trazem as vezes uma animacao
	# vazia de 1 fotograma, "Take 001", que deixava a pessoa parada de bracos abertos).
	var chosen := ""
	var best_len := 0.0
	for nm in ap.get_animation_list():
		var low := str(nm).to_lower()
		if low == "reset":
			continue
		var an := ap.get_animation(nm)
		var ln := an.length if an != null else 0.0
		if low.contains("walk") or low.contains("andar"):
			ln += 100.0
		if chosen == "" or ln > best_len:
			chosen = str(nm)
			best_len = ln
	if chosen == "":
		return
	if not anim_reported:
		anim_reported = true
		print("Pessoas: animacao usada = '", chosen, "' (", snappedf(ap.get_animation(chosen).length, 0.01), " s). Todas: ", ap.get_animation_list())
	var anim := ap.get_animation(chosen)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR
	ap.play(chosen)
	ap.seek(rng.randf_range(0.0, 1.0), true)


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r != null:
			return r
	return null


## Altura do modelo (para corrigir modelos em centimetros ou gigantes).
func _model_height(n: Node) -> float:
	var hmax := 0.0
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = c
		var box := mi.global_transform * mi.get_aabb()
		hmax = maxf(hmax, box.size.y)
	return hmax


func _spawn(pd: Dictionary) -> void:
	if pd.has("node"):
		(pd["node"] as Node).queue_free()
	var pp := Vector2(player.position.x, player.position.z)
	var ids: Array = guide.adj.keys()
	var a := -1
	for attempt in range(60):
		var cand := int(ids[rng.randi_range(0, ids.size() - 1)])
		var cpos: Vector2 = guide.id_to_pos[cand]
		var d := cpos.distance_to(pp)
		if d > 25.0 and d < 140.0 and guide.adj[cand].size() > 0:
			a = cand
			break
	if a == -1:
		a = int(ids[rng.randi_range(0, ids.size() - 1)])
	var nb: Array = guide.adj[a].keys()
	if nb.is_empty():
		return
	var b := int(nb[rng.randi_range(0, nb.size() - 1)])
	var scene: PackedScene = models[rng.randi_range(0, models.size() - 1)]
	var node := scene.instantiate() as Node3D
	if node == null:
		return
	add_child(node)
	CarMesh.style_node(node)   # sem transparencias falsas; cel-shading no estilo Anime
	var h := _model_height(node)
	if h > 3.5 or (h > 0.01 and h < 0.9):
		var k := 1.75 / h
		node.scale = Vector3(k, k, k)
	_start_walk(node)
	pd["node"] = node
	pd["a"] = a
	pd["b"] = b
	pd["t"] = rng.randf_range(0.0, 5.0)
	pd["side"] = 1.0 if rng.randf() < 0.5 else -1.0
	pd["speed"] = rng.randf_range(1.1, 1.5)
	pd["half"] = float(guide.edge_width.get(Vector2i(a, b), 6.0)) / 2.0


func _physics_process(delta: float) -> void:
	if peds.is_empty() or player == null:
		return
	hit_cooldown = maxf(0.0, hit_cooldown - delta)
	var pp := Vector2(player.position.x, player.position.z)
	var car_speed := absf(float(player.get("speed")))
	for pd in peds:
		if not pd.has("node"):
			continue
		var pa: Vector2 = guide.id_to_pos[int(pd["a"])]
		var pb: Vector2 = guide.id_to_pos[int(pd["b"])]
		var seg := pa.distance_to(pb)
		pd["t"] = float(pd["t"]) + float(pd["speed"]) * delta
		if float(pd["t"]) >= seg:
			# chegou ao fim do troco: segue para outro (sem voltar para tras, se puder)
			var cur := int(pd["b"])
			var back := int(pd["a"])
			var opts: Array = []
			for m in guide.adj[cur].keys():
				if int(m) != back:
					opts.append(int(m))
			pd["a"] = cur
			pd["b"] = int(opts[rng.randi_range(0, opts.size() - 1)]) if not opts.is_empty() else back
			pd["t"] = 0.0
			pd["half"] = float(guide.edge_width.get(Vector2i(int(pd["a"]), int(pd["b"])), 6.0)) / 2.0
			continue
		var f := (pb - pa).normalized()
		if f == Vector2.ZERO:
			continue
		var right := Vector2(-f.y, f.x)
		var pos := pa + f * float(pd["t"]) + right * float(pd["side"]) * (float(pd["half"]) + 1.2)
		var node: Node3D = pd["node"]
		var py: float = _gh(pos) + float(guide.road_height) - 0.1
		if get_parent() != null and get_parent().has_method("walk_y"):
			py = float(get_parent().call("walk_y", pos))
		node.global_position = Vector3(pos.x, py, pos.y)
		node.rotation.y = atan2(f.x, f.y)   # os modelos olham para +Z
		# Atropelamento
		if pos.distance_to(pp) < 1.4 and car_speed > 1.5 and hit_cooldown <= 0.0:
			hit_cooldown = 3.0
			player.call("fine", "ATROPELOU UM PEÃO! Infração muito grave.", 500, 100)
			_spawn(pd)
			continue
		if pos.distance_to(pp) > 180.0:
			_spawn(pd)
