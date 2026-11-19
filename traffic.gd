extends Node3D
const CarMesh := preload("res://car_mesh.gd")
## Transito: carros que andam pelas ruas reais, pela direita, respeitando
## os sentidos unicos. Travam se houver um carro (ou tu) a frente.
## Sao solidos: se bateres neles, conta como batida.

@export var car_count: int = 28
@export var lane_offset: float = 1.8

var guide: Node
var cars: Array = []
var rng := RandomNumberGenerator.new()
var debug_timer: float = 0.0
var car_models: Array = []        # modelos 3D reais da pasta res://carros (PackedScene)
var model_names: Array = []


func setup(g: Node) -> void:
	guide = g
	rng.randomize()
	for i in range(car_count):
		var body := _make_body(i)
		add_child(body)
		var cruise := rng.randf_range(7.0, 12.5)
		var c := {
			"body": body, "a": 0, "b": 0, "t": 0.0,
			"speed": cruise, "cruise": cruise, "stuck": 0.0,
			"pos": Vector2.ZERO, "dir": Vector2(0.0, -1.0), "yaw": 0.0,
		}
		cars.append(c)
		_respawn(c)
		_place(c, 0.0)   # nunca ficam todos na origem do mundo
	print("Transito: ", cars.size(), " carros (os modelos reais entram daqui a pouco)")
	_load_car_models.call_deferred()


## Modelos de carros reais (.glb, .gltf ou .fbx) na pasta res://carros (e subpastas).
## Cada modelo e "achatado" numa so malha com o tamanho real (car_mesh.flatten_scene):
## carros com 4,3 m, autocarros ("bus"/"autocarro" no nome) com 11 m.
## Ficam de fora: o carro da jogadora (meu_carro), ficheiros com varios carros lado a lado
## e modelos pesados demais para o transito (mais de 150 mil triangulos).
func _load_car_models() -> void:
	await get_tree().create_timer(1.5).timeout   # primeiro o jogo aparece, depois os modelos
	var dir := DirAccess.open("res://carros")
	if dir == null:
		print("Carros reais: 0 (cria a pasta 'carros' e poe la modelos .glb)")
		return
	var files: Array = []
	for f in dir.get_files():
		files.append("res://carros/" + f)
	for sub in dir.get_directories():
		var d2 := DirAccess.open("res://carros/" + sub)
		if d2 != null:
			for f2 in d2.get_files():
				files.append("res://carros/" + sub + "/" + f2)
	for path in files:
		var low := str(path).to_lower()
		if low.get_file().begins_with("meu_carro"):
			continue   # este e o carro da jogadora, nao entra no transito
		if not (low.ends_with(".glb") or low.ends_with(".gltf") or low.ends_with(".fbx")):
			continue
		print("Carros reais: a preparar ", low.get_file(), " ...")
		await get_tree().process_frame   # um modelo de cada vez, sem congelar o jogo
		var is_bus := low.contains("bus") or low.contains("autocarro")
		var mesh: ArrayMesh = CarMesh.flatten_cached(str(path), 11.0 if is_bus else 4.3, false, low.contains("inverter"), 150000, 0.0 if is_bus else 0.55)
		if mesh == null:
			print("Carros reais: '", low.get_file(), "' ignorado (pesado demais ou varios carros no mesmo ficheiro).")
			continue
		var box := mesh.get_aabb()
		if not is_bus and box.size.x > box.size.z * 0.55:
			print("Carros reais: '", low.get_file(), "' parece ter varios carros juntos. Ignorado.")
			continue
		var tris := int(mesh.get_faces().size() / 3.0)
		if tris > 150000:
			print("Carros reais: '", low.get_file(), "' e pesado demais para o transito (", tris, " triangulos). Bom para 'meu_carro'.")
			continue
		car_models.append(mesh)
		model_names.append(low)
	print("Carros reais: ", car_models.size(), " modelos")
	if car_models.is_empty():
		return
	# troca os carros feitos por codigo pelos modelos reais
	var share := 1.0 if car_models.size() >= 3 else 0.8
	var n_bus := 0
	for c in cars:
		if rng.randf() < share:
			var k := rng.randi_range(0, car_models.size() - 1)
			# no maximo 2 autocarros no transito (o resto sao carros)
			var tries := 0
			while _is_bus(str(model_names[k])) and (n_bus >= 2 or rng.randf() < 0.7) and tries < 10:
				k = rng.randi_range(0, car_models.size() - 1)
				tries += 1
			if _is_bus(str(model_names[k])):
				n_bus += 1
			_use_model(c["body"], car_models[k], str(model_names[k]))


## Bateste neste carro: fica parado uns segundos, empurrado e um pouco rodado (como no GTA).
func hit(body: Object, push_dir: Vector3, impact: float) -> void:
	for c in cars:
		if c["body"] == body:
			c["stun"] = clampf(impact * 0.5, 2.0, 6.0)
			c["speed"] = 0.0
			var off: Vector2 = c.get("off", Vector2.ZERO)
			off += Vector2(push_dir.x, push_dir.z).normalized() * minf(impact * 0.12, 2.5)
			c["off"] = off.limit_length(3.0)
			c["spin"] = float(c.get("spin", 0.0)) + (rng.randf() - 0.5) * minf(impact * 0.06, 0.9)
			return


func _is_bus(nm: String) -> bool:
	return nm.contains("bus") or nm.contains("autocarro")


## Troca o carro desenhado por codigo pelo modelo real (ja com o tamanho certo).
func _use_model(body: Node3D, mesh: ArrayMesh, _fname: String) -> void:
	for c in body.get_children():
		if c is MeshInstance3D:
			c.queue_free()
		if c is CollisionShape3D:
			var box := mesh.get_aabb()
			var shape := BoxShape3D.new()
			shape.size = Vector3(box.size.x, box.size.y * 0.8, box.size.z)
			(c as CollisionShape3D).shape = shape
			(c as CollisionShape3D).position = Vector3(0.0, box.size.y * 0.45, 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = 350.0
	body.add_child(mi)


func _respawn(c: Dictionary) -> void:
	c["off"] = Vector2.ZERO
	c["spin"] = 0.0
	c["stun"] = 0.0
	var player: Node3D = guide.car
	var pp := Vector2(player.position.x, player.position.z)
	var a := -1
	# Metade dos carros nasce na rua do percurso, a frente do jogador.
	if rng.randf() < 0.5:
		var ahead: Array = []
		for id in guide.route_ids:
			var rp: Vector2 = guide.id_to_pos[int(id)]
			var rd := rp.distance_to(pp)
			if rd > 60.0 and rd < 260.0 and guide.out[int(id)].size() > 0:
				ahead.append(int(id))
		if not ahead.is_empty():
			a = int(ahead[rng.randi_range(0, ahead.size() - 1)])
	if a == -1:
		var near: Array = []
		var any: Array = []
		for id in guide.out.keys():
			if guide.out[id].size() == 0:
				continue
			any.append(id)
			var pos: Vector2 = guide.id_to_pos[int(id)]
			var d := pos.distance_to(pp)
			if d > 60.0 and d < 300.0:
				near.append(id)
		var starts: Array = near if not near.is_empty() else any
		if starts.is_empty():
			return
		a = int(starts[rng.randi_range(0, starts.size() - 1)])
	var opts: Array = guide.out[a].keys()
	c["a"] = a
	c["b"] = int(opts[rng.randi_range(0, opts.size() - 1)])
	c["t"] = rng.randf_range(0.0, 15.0)
	c["stuck"] = 0.0
	c["speed"] = c["cruise"]


func _make_body(i: int) -> AnimatableBody3D:
	# Cores reais de carros (muitos cinzentos, brancos e pretos) e taxis de Lisboa.
	var palette: Array[Color] = [
		Color(0.55, 0.56, 0.58), Color(0.85, 0.86, 0.87), Color(0.06, 0.06, 0.07), Color(0.30, 0.31, 0.33),
		Color(0.10, 0.17, 0.35), Color(0.55, 0.06, 0.06), Color(0.72, 0.72, 0.70), Color(0.20, 0.30, 0.22),
	]
	var r := rng.randf()
	var kind: int = CarMesh.SEDAN
	if r < 0.35:
		kind = CarMesh.HATCH
	elif r < 0.45:
		kind = CarMesh.VAN
	elif r < 0.55:
		kind = CarMesh.TAXI
	var paint: Color = palette[i % palette.size()]
	var roof := paint
	if kind == CarMesh.TAXI:
		paint = Color(0.04, 0.04, 0.045)
		roof = Color(0.08, 0.32, 0.18)
	elif kind == CarMesh.VAN:
		paint = Color(0.9, 0.9, 0.9)
		roof = paint
	var info: Dictionary = CarMesh.build_car(kind, paint, roof, true)
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false   # ligado, prendia os carros na origem do mundo

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, float(info["len"]))
	cs.shape = box
	cs.position = Vector3(0.0, 0.85, 0.0)
	body.add_child(cs)

	var mi := MeshInstance3D.new()
	mi.mesh = info["mesh"]
	mi.visibility_range_end = 350.0
	body.add_child(mi)
	return body


func _pick_next(node: int, from: int) -> int:
	var opts: Array = guide.out[node].keys()
	if opts.is_empty():
		return -1
	var filtered: Array = []
	for o in opts:
		if int(o) != from:
			filtered.append(o)
	if filtered.is_empty():
		filtered = opts
	return int(filtered[rng.randi_range(0, filtered.size() - 1)])


## Poe o carro no sitio certo do troco a->b. Com delta = 0 roda de imediato;
## com delta > 0 a rotacao e suavizada (nao "salta" nas curvas).
func _place(c: Dictionary, delta: float) -> void:
	var pa: Vector2 = guide.id_to_pos[int(c["a"])]
	var pb: Vector2 = guide.id_to_pos[int(c["b"])]
	var f := (pb - pa).normalized()
	if f == Vector2.ZERO:
		f = c["dir"]
	var pos := pa + f * float(c["t"]) + Vector2(-f.y, f.x) * lane_offset
	var off: Vector2 = c.get("off", Vector2.ZERO)
	pos += off
	var target_yaw := atan2(-f.x, -f.y) + float(c.get("spin", 0.0))
	var yaw: float = target_yaw
	if delta > 0.0:
		yaw = lerp_angle(float(c["yaw"]), target_yaw, clampf(delta * 8.0, 0.0, 1.0))
	var body: Node3D = c["body"]
	var gy := 0.0
	var pitch := 0.0
	var ter = guide.get("terrain")
	if ter != null and bool(ter.get("ok")):
		gy = ter.h2(pos)
		pitch = atan2(float(ter.h2(pos + f * 2.0)) - float(ter.h2(pos - f * 2.0)), 4.0)
	body.global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), Vector3(pos.x, gy + guide.road_height, pos.y))
	c["pos"] = pos
	c["dir"] = f
	c["yaw"] = yaw


func _physics_process(delta: float) -> void:
	var player: Node3D = guide.car
	var pp := Vector2(player.position.x, player.position.z)

	# Diagnostico: de 3 em 3 segundos escreve na Saida onde estao os carros.
	debug_timer += delta
	if debug_timer > 3.0 and not cars.is_empty():
		debug_timer = 0.0
		var near_count := 0
		for k in range(cars.size()):
			var ck: Dictionary = cars[k]
			var kp: Vector2 = ck["pos"]
			if kp.distance_to(pp) < 150.0:
				near_count += 1
		var moving := 0
		for k in range(cars.size()):
			var cm: Dictionary = cars[k]
			if float(cm["speed"]) > 1.0:
				moving += 1
		var c0: Dictionary = cars[0]
		var b0: Node3D = c0["body"]
		pass  # print("[transito] perto (<150 m): ", near_count, " | a andar: ", moving, "/", cars.size(), " | carro 0: pos=", c0["pos"], " corpo=", Vector2(b0.global_position.x, b0.global_position.z), " vel=", snappedf(float(c0["speed"]), 0.1))
	var tram_pos: Array = []
	var tr_node = guide.get("trams")
	if tr_node != null:
		tram_pos = tr_node.call("positions")
	for i in range(cars.size()):
		var c: Dictionary = cars[i]
		var pos: Vector2 = c["pos"]
		var dir: Vector2 = c["dir"]
		var side := Vector2(-dir.y, dir.x)

		# Velocidade: a de cada condutor, mas nunca acima do limite da rua (como na vida real)
		var lim_kmh: float = float(guide.edge_limit.get(Vector2i(int(c["a"]), int(c["b"])), 50.0))
		var target := minf(float(c["cruise"]), maxf(lim_kmh, 20.0) / 3.6 * 0.92)
		# Travagem: ha alguem a frente, na mesma faixa? (olha mais longe quanto mais depressa vai)
		var look := 10.0 + float(c["speed"]) * 1.6
		var others: Array = [pp]
		others.append_array(tram_pos)
		for j in range(cars.size()):
			if j != i:
				var oc: Dictionary = cars[j]
				others.append(oc["pos"])
		for q in others:
			var dlt: Vector2 = q - pos
			var ahead := dlt.dot(dir)
			if ahead > 0.0 and ahead < look and absf(dlt.dot(side)) < 2.6:
				# trava de forma a ficar parado ~6 m atras (distancia de seguranca)
				target = minf(target, sqrt(2.0 * 3.5 * maxf(ahead - 6.5, 0.0)))
		# Semaforos e STOP: travar ate a linha de paragem.
		var waiting := false
		if guide.lights != null:
			var ea: int = int(c["a"])
			var eb: int = int(c["b"])
			var seg_len: float = guide.id_to_pos[ea].distance_to(guide.id_to_pos[eb])
			var stopped_key := Vector2i(ea, eb)
			var done: bool = c.get("stopped_at", Vector2i(-1, -1)) == stopped_key
			var sd: float = guide.lights.call("stop_distance", ea, eb, seg_len - float(c["t"]), done)
			if sd >= 0.0:
				waiting = true
				if sd < 1.5:
					target = 0.0
				else:
					target = minf(target, sqrt(2.0 * 3.0 * maxf(sd - 1.5, 0.0)))
				if sd < 4.0 and float(c["speed"]) < 0.3:
					c["stopped_at"] = stopped_key
					c["stuck"] = 0.0
		var stun := float(c.get("stun", 0.0))
		if stun > 0.0:
			c["stun"] = stun - delta
			target = 0.0
		else:
			# depois da batida volta devagar para a sua faixa
			var off0: Vector2 = c.get("off", Vector2.ZERO)
			if off0 != Vector2.ZERO:
				c["off"] = off0.move_toward(Vector2.ZERO, 0.6 * delta)
				c["spin"] = move_toward(float(c.get("spin", 0.0)), 0.0, 0.3 * delta)
		var sp := float(c["speed"])
		if stun > 0.0:
			sp = 0.0
		# acelera ~2 m/s2 (carro normal); trava ate 4 m/s2, ou 8 m/s2 se for preciso parar de repente
		var dec := 8.0 if target < sp - 4.0 else 4.0
		sp = move_toward(sp, target, (dec if target < sp else 2.0) * delta)
		c["speed"] = sp
		if sp < 0.1 and not waiting:
			c["stuck"] = float(c["stuck"]) + delta
		else:
			c["stuck"] = 0.0

		c["t"] = float(c["t"]) + sp * delta
		for guard in range(6):
			var pa: Vector2 = guide.id_to_pos[int(c["a"])]
			var pb: Vector2 = guide.id_to_pos[int(c["b"])]
			var seg := pa.distance_to(pb)
			if float(c["t"]) < seg:
				break
			c["t"] = float(c["t"]) - seg
			var nxt := _pick_next(int(c["b"]), int(c["a"]))
			if nxt == -1:
				_respawn(c)
				break
			c["a"] = c["b"]
			c["b"] = nxt
		_place(c, delta)

		# Se ficou preso ou ficou longe demais, volta a nascer perto de ti.
		var np: Vector2 = c["pos"]
		if float(c["stuck"]) > 30.0 or np.distance_to(pp) > 380.0:
			_respawn(c)
			_place(c, 0.0)
