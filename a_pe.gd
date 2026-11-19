extends CharacterBody3D
## A PE (tecla O no carro): sais do carro e andas pela cidade, como no GTA.
##   W / S ......... andar para a frente / para tras
##   A / D ......... virar (ou rodar com o rato: clica no jogo para prender o rato, Esc solta)
##   Shift ......... correr
##   O ............. voltar a entrar no carro (perto dele)
## Bate nos predios e nos carros estacionados (tem colisao); sobe para o passeio sozinho.

const WALK := 1.5      # m/s (passo normal)
const RUN := 4.2       # m/s (a correr)
const EYE := 1.62      # altura dos olhos

var car: Node3D
var loader: Node
var cam: Camera3D
var yaw: float = 0.0
var pitch: float = 0.0
var bob: float = 0.0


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
	cam.position = Vector3(0.0, EYE, 0.0)
	cam.fov = 75.0
	cam.far = 1500.0
	add_child(cam)
	cam.make_current()
	_snap_to_ground()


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
	cam.rotation.x = pitch
	var spd := RUN if Input.is_physical_key_pressed(KEY_SHIFT) else WALK
	var dir := -global_transform.basis.z
	dir.y = 0.0
	velocity = dir.normalized() * fwd_in * spd
	move_and_slide()
	_snap_to_ground()
	# balanco dos passos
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
