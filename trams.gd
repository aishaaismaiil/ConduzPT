extends Node3D
## Eletricos amarelos de Lisboa a circular nas linhas reais (railway=tram do OpenStreetMap).
## Andam devagar, param se houver alguem a frente e, no fim da linha, voltam para tras.
## Sao solidos: se bateres num, conta como batida.

const CarMesh := preload("res://car_mesh.gd")

@export var tram_count: int = 6
const CRUISE: float = 7.0   # m/s (~25 km/h)

var player: Node3D
var ter = null              # alturas reais (posto pelo city_loader)
var height: float = 0.3
var pos_of: Array[Vector2] = []
var key_to_id: Dictionary = {}
var adj: Dictionary = {}
var trams: Array = []
var rng := RandomNumberGenerator.new()


func setup(lines: Array, h: float, p: Node3D) -> void:
	player = p
	height = h
	rng.randomize()
	for line in lines:
		var prev := -1
		for q in line:
			var id := _id(Vector2(float(q[0]), float(q[1])))
			if prev != -1 and prev != id:
				adj[prev][id] = true
				adj[id][prev] = true
			prev = id
	if pos_of.size() < 2:
		return
	var mesh: ArrayMesh = CarMesh.build_tram()
	var starts: Array = adj.keys()
	for i in range(tram_count):
		var a := int(starts[rng.randi_range(0, starts.size() - 1)])
		var nb: Array = adj[a].keys()
		if nb.is_empty():
			continue
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(2.3, 2.9, 8.4)
		cs.shape = bx
		cs.position = Vector3(0.0, 1.55, 0.0)
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.visibility_range_end = 450.0
		body.add_child(mi)
		add_child(body)
		var t := {"body": body, "a": a, "b": int(nb[rng.randi_range(0, nb.size() - 1)]), "t": 0.0,
			"speed": 0.0, "yaw": 0.0, "pos": pos_of[a], "dir": Vector2(0.0, -1.0)}
		trams.append(t)
		_place(t, 0.0)
	print("Eletricos: ", trams.size(), " em ", pos_of.size(), " pontos de linha")


func _id(p: Vector2) -> int:
	var key := Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0))
	if key_to_id.has(key):
		return key_to_id[key]
	var id := pos_of.size()
	key_to_id[key] = id
	pos_of.append(p)
	adj[id] = {}
	return id


## Posicoes dos eletricos (o transito usa isto para nao lhes bater).
func positions() -> Array:
	var res: Array = []
	for t in trams:
		res.append(t["pos"])
	return res


func _place(t: Dictionary, delta: float) -> void:
	var pa: Vector2 = pos_of[int(t["a"])]
	var pb: Vector2 = pos_of[int(t["b"])]
	var f := (pb - pa).normalized()
	if f == Vector2.ZERO:
		f = t["dir"]
	var pos := pa + f * float(t["t"])
	var target_yaw := atan2(-f.x, -f.y)
	var yaw: float = target_yaw
	if delta > 0.0:
		yaw = lerp_angle(float(t["yaw"]), target_yaw, clampf(delta * 3.0, 0.0, 1.0))
	var body: Node3D = t["body"]
	var gy := 0.0
	var pitch := 0.0
	if ter != null and bool(ter.get("ok")):
		gy = ter.h2(pos)
		pitch = atan2(float(ter.h2(pos + f * 3.0)) - float(ter.h2(pos - f * 3.0)), 6.0)
	body.global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), Vector3(pos.x, gy + height, pos.y))
	t["pos"] = pos
	t["dir"] = f
	t["yaw"] = yaw


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var pp := Vector2(player.position.x, player.position.z)
	for t in trams:
		var pos: Vector2 = t["pos"]
		var dir: Vector2 = t["dir"]
		var target := CRUISE
		var dlt := pp - pos
		var ahead := dlt.dot(dir)
		if ahead > 0.0 and ahead < 18.0 and absf(dlt.dot(Vector2(-dir.y, dir.x))) < 2.6:
			target = 0.0 if ahead < 10.0 else 2.5
		var sp: float = move_toward(float(t["speed"]), target, (3.0 if target < float(t["speed"]) else 0.8) * delta)
		t["speed"] = sp
		t["t"] = float(t["t"]) + sp * delta
		for _guard in range(6):
			var seg: float = pos_of[int(t["a"])].distance_to(pos_of[int(t["b"])])
			if float(t["t"]) < seg:
				break
			t["t"] = float(t["t"]) - seg
			var cur := int(t["b"])
			var back := int(t["a"])
			var opts: Array = []
			for m in adj[cur].keys():
				if int(m) != back:
					opts.append(int(m))
			t["a"] = cur
			if opts.is_empty():
				t["b"] = back   # fim da linha: volta para tras
				t["speed"] = 0.0
			else:
				t["b"] = int(opts[rng.randi_range(0, opts.size() - 1)])
		_place(t, delta)
