extends Node3D
## Transito: carros que andam pelas ruas reais, pela direita, respeitando
## os sentidos unicos. Travam se houver um carro (ou tu) a frente.
## Sao solidos: se bateres neles, conta como batida.

@export var car_count: int = 28
@export var lane_offset: float = 1.8

var guide: Node
var cars: Array = []
var rng := RandomNumberGenerator.new()
var debug_timer: float = 0.0


func setup(g: Node) -> void:
	guide = g
	rng.randomize()
	for i in range(car_count):
		var body := _make_body(i)
		add_child(body)
		var cruise := rng.randf_range(8.0, 13.0)
		var c := {
			"body": body, "a": 0, "b": 0, "t": 0.0,
			"speed": cruise, "cruise": cruise, "stuck": 0.0,
			"pos": Vector2.ZERO, "dir": Vector2(0.0, -1.0), "yaw": 0.0,
		}
		cars.append(c)
		_respawn(c)
		_place(c, 0.0)   # nunca ficam todos na origem do mundo
	print("Transito: ", cars.size(), " carros")


func _respawn(c: Dictionary) -> void:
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
	var palette: Array[Color] = [
		Color(0.15, 0.35, 0.75),
		Color(0.9, 0.9, 0.9),
		Color(0.15, 0.15, 0.17),
		Color(0.85, 0.7, 0.1),
		Color(0.2, 0.55, 0.3),
		Color(0.6, 0.6, 0.65),
	]
	var body := AnimatableBody3D.new()
	# IMPORTANTE: sync_to_physics tem de estar desligado. Ligado, o Godot repoe
	# o corpo na ultima posicao "fisica" sempre que o mudamos por codigo, e os
	# carros ficavam todos parados na origem do mundo (um so ponto no mini-mapa).
	body.sync_to_physics = false

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, 4.0)
	cs.shape = box
	cs.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(cs)

	var paint := StandardMaterial3D.new()
	paint.albedo_color = palette[i % palette.size()]
	paint.metallic = 0.3
	paint.roughness = 0.4
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.12, 0.15, 0.2)
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.05, 0.05, 0.06)

	var hull := MeshInstance3D.new()
	var hull_mesh := BoxMesh.new()
	hull_mesh.size = Vector3(1.8, 0.6, 4.0)
	hull.mesh = hull_mesh
	hull.position = Vector3(0.0, 0.6, 0.0)
	hull.material_override = paint
	body.add_child(hull)

	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.6, 0.55, 2.0)
	cabin.mesh = cabin_mesh
	cabin.position = Vector3(0.0, 1.15, 0.3)
	cabin.material_override = glass
	body.add_child(cabin)

	for x in [-0.95, 0.95]:
		for z in [-1.3, 1.3]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.35
			cyl.bottom_radius = 0.35
			cyl.height = 0.25
			wheel.mesh = cyl
			wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			wheel.position = Vector3(x, 0.35, z)
			wheel.material_override = rubber
			body.add_child(wheel)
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
	var target_yaw := atan2(-f.x, -f.y)
	var yaw: float = target_yaw
	if delta > 0.0:
		yaw = lerp_angle(float(c["yaw"]), target_yaw, clampf(delta * 8.0, 0.0, 1.0))
	var body: Node3D = c["body"]
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, guide.road_height, pos.y))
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
		print("[transito] perto (<150 m): ", near_count, " | a andar: ", moving, "/", cars.size(), " | carro 0: pos=", c0["pos"], " corpo=", Vector2(b0.global_position.x, b0.global_position.z), " vel=", snappedf(float(c0["speed"]), 0.1))
	for i in range(cars.size()):
		var c: Dictionary = cars[i]
		var pos: Vector2 = c["pos"]
		var dir: Vector2 = c["dir"]
		var side := Vector2(-dir.y, dir.x)

		# Travagem: ha alguem a frente, na mesma faixa?
		var target := float(c["cruise"])
		var others: Array = [pp]
		for j in range(cars.size()):
			if j != i:
				var oc: Dictionary = cars[j]
				others.append(oc["pos"])
		for q in others:
			var dlt: Vector2 = q - pos
			var ahead := dlt.dot(dir)
			if ahead > 0.0 and ahead < 16.0 and absf(dlt.dot(side)) < 2.8:
				target = 0.0 if ahead < 8.0 else minf(target, 4.0)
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
					target = minf(target, sqrtf(2.0 * 3.0 * maxf(sd - 1.5, 0.0)))
				if sd < 4.0 and float(c["speed"]) < 0.3:
					c["stopped_at"] = stopped_key
					c["stuck"] = 0.0
		var sp := float(c["speed"])
		sp = move_toward(sp, target, (14.0 if target < sp else 5.0) * delta)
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
