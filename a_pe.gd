extends CharacterBody3D
## A PE (tecla O no carro): sais do carro e andas pela cidade, como no GTA.
## Ves a tua personagem por tras (a primeira pessoa com animacao da pasta res://pessoas, por
## exemplo do Mixamo). Tecla C: vista por tras / pelos olhos.
##   W / S ......... andar para a frente / para tras
##   A / D ......... virar (ou rodar com o rato: clica no jogo para prender o rato, Esc solta)
##   Shift ......... correr
##   O ............. voltar a entrar no carro (perto dele)
##   C ............. vista por tras da personagem / pelos olhos
## Bate nos predios e nos carros estacionados (tem colisao); sobe para o passeio sozinho.

const WALK := 1.5      # m/s (passo normal)
const RUN := 4.2       # m/s (a correr)
const EYE := 1.62      # altura dos olhos

const CarMesh := preload("res://car_mesh.gd")

var car: Node3D
var loader: Node
var cam: Camera3D
var yaw: float = 0.0
var pitch: float = 0.0
var bob: float = 0.0
var avatar: Node3D
var anim: AnimationPlayer
var walk_name := ""
var third := true                # camara por tras da personagem (C troca)
var c_was := false


func start(the_car: Node3D, pos: Vector3) -> void:
	car = the_car
	loader = car.get_parent()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.75
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0.0, 0.88, 0.0)
	add_child(cs)
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	global_position = pos
	yaw = car.rotation.y
	rotation.y = yaw
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 1500.0
	add_child(cam)
	cam.make_current()
	_load_avatar()
	_apply_cam()
	_snap_to_ground()


## A tua personagem: o primeiro modelo com animacao da pasta pessoas.
func _load_avatar() -> void:
	var dir := DirAccess.open("res://pessoas")
	if dir != null:
		for f in dir.get_files():
			var fl := f.to_lower()
			if not (fl.ends_with(".fbx") or fl.ends_with(".glb") or fl.ends_with(".gltf")):
				continue
			var res = load("res://pessoas/" + f)
			if not (res is PackedScene):
				continue
			var n: Node = (res as PackedScene).instantiate()
			var ap := _find_anim(n)
			if ap == null:
				n.free()
				continue
			avatar = n as Node3D
			anim = ap
			break
	if avatar == null:
		# sem modelos: um boneco simples (corpo e cabeca)
		avatar = Node3D.new()
		var body_m := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.25
		cap.height = 1.45
		body_m.mesh = cap
		body_m.position.y = 0.75
		avatar.add_child(body_m)
		var head := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.13
		sp.height = 0.26
		head.mesh = sp
		head.position.y = 1.62
		avatar.add_child(head)
	add_child(avatar)
	CarMesh.style_node(avatar)   # sem transparencias falsas; cel-shading no estilo Anime
	avatar.rotation.y = PI   # os modelos do Mixamo olham para +Z; aqui a frente e -Z
	var h := _height(avatar)
	if h > 0.01 and (h > 2.3 or h < 1.3):
		var k := 1.75 / h
		avatar.scale = Vector3(k, k, k)
	if anim != null:
		var best := 0.0
		for nm in anim.get_animation_list():
			if str(nm).to_lower() == "reset":
				continue
			var a := anim.get_animation(nm)
			if a != null and a.length > best:
				best = a.length
				walk_name = str(nm)
		if walk_name != "":
			anim.get_animation(walk_name).loop_mode = Animation.LOOP_LINEAR
			anim.play(walk_name)
			anim.speed_scale = 0.0


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r != null:
			return r
	return null


func _height(n: Node) -> float:
	var hmax := 0.0
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = c
		hmax = maxf(hmax, (mi.transform * mi.get_aabb()).size.y)
	return hmax


func _apply_cam() -> void:
	if third:
		cam.position = Vector3(0.0, 2.1, 3.4)
		cam.rotation = Vector3(-0.22, 0.0, 0.0)
		avatar.visible = true
	else:
		cam.position = Vector3(0.0, EYE, 0.0)
		avatar.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		yaw -= mm.relative.x * 0.004
		pitch = clampf(pitch - mm.relative.y * 0.004, -1.2, 1.2)


func _physics_process(delta: float) -> void:
	var fwd_in := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		fwd_in += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		fwd_in -= 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		yaw += 2.0 * delta
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		yaw -= 2.0 * delta
	rotation.y = yaw
	var c_now := Input.is_physical_key_pressed(KEY_C)
	if c_now and not c_was:
		third = not third
		_apply_cam()
	c_was = c_now
	cam.rotation.x = (pitch - 0.22) if third else pitch
	var spd := RUN if Input.is_physical_key_pressed(KEY_SHIFT) else WALK
	var dir := -global_transform.basis.z
	dir.y = 0.0
	velocity = dir.normalized() * fwd_in * spd
	move_and_slide()
	_snap_to_ground()
	# animacao da personagem: anda quando te mexes (mais depressa a correr), para quando paras
	if anim != null and walk_name != "":
		anim.speed_scale = (spd / WALK) * signf(fwd_in) if absf(fwd_in) > 0.0 else 0.0
	# balanco dos passos (so na vista pelos olhos)
	if not third:
		if absf(fwd_in) > 0.0:
			bob += delta * spd * 5.5
			cam.position.y = EYE + sin(bob) * 0.035 * spd / WALK
		else:
			cam.position.y = lerpf(cam.position.y, EYE, 8.0 * delta)


## Os pes ficam no chao: no passeio (15 cm acima) ou na estrada.
func _snap_to_ground() -> void:
	if loader == null:
		return
	var p := Vector2(global_position.x, global_position.z)
	var ter = loader.get("ter")
	var road_h: float = float(loader.get("road_height"))
	var gy := road_h
	if ter != null and bool(ter.get("ok")):
		gy += float(ter.h2(p))
	if loader.has_method("on_asphalt") and not bool(loader.call("on_asphalt", p, 0.0)) and loader.has_method("walk_y"):
		gy = maxf(gy, float(loader.call("walk_y", p)))
	global_position.y = gy
