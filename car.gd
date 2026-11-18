extends CharacterBody3D
## Carro (estilo arcade). W/S ou setas: acelerar/travar. A/D ou setas: virar.
## Espaco: travao de mao. Tem colisoes (CharacterBody3D).
## Camara: C = trocar entre "condutor" (dentro do carro) e "atras do carro".
## Q / E (manter) = olhar para a esquerda / direita. X (manter) = olhar para tras.
## M = ligar/desligar o espelho retrovisor.
## O carro e a camara sao criados por codigo, nao precisas de por nada na cena.

@export var max_speed: float = 28.0        # metros por segundo (28 = ~100 km/h)
@export var acceleration: float = 10.0
@export var brake_force: float = 22.0
@export var friction: float = 4.0
@export var turn_rate: float = 1.8         # radianos por segundo
@export var ground_y: float = 0.3

var speed: float = 0.0
var crashes: int = 0
var crash_cooldown: float = 0.0
var cam: Camera3D
var tail_mat: StandardMaterial3D

# Camara do condutor (lugar da esquerda, como em Portugal).
const DRIVER_POS := Vector3(-0.4, 1.3, 0.2)
const CHASE_POS := Vector3(0.0, 3.5, 8.0)
var driver_view: bool = true
var look_yaw: float = 0.0
var c_was_down: bool = false
var m_was_down: bool = false

# Espelho retrovisor (uma segunda camara pequena, virada para tras).
var mirror_layer: CanvasLayer
var mirror_vp: SubViewport
var mirror_cam: Camera3D
var mirror_frame: ColorRect
var mirror_on: bool = true


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_build_collision()
	_build_body()
	_build_interior()
	_build_camera()
	_build_mirror()


func place_at(pos: Vector3, yaw: float) -> void:
	position = pos
	rotation.y = yaw
	speed = 0.0
	velocity = Vector3.ZERO


func _build_collision() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, 4.0)
	cs.shape = box
	cs.position = Vector3(0.0, 0.9, 0.0)
	add_child(cs)


func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	add_child(mi)


func _build_body() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.8, 0.1, 0.1)
	paint.metallic = 0.4
	paint.roughness = 0.35
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.12, 0.17, 0.22)
	glass.roughness = 0.1
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.05, 0.05, 0.06)
	var head := StandardMaterial3D.new()
	head.albedo_color = Color(1.0, 0.97, 0.8)
	head.emission_enabled = true
	head.emission = Color(1.0, 0.95, 0.7)
	head.emission_energy_multiplier = 2.0
	tail_mat = StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.9, 0.05, 0.05)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(1.0, 0.05, 0.05)
	tail_mat.emission_energy_multiplier = 0.6

	_box(Vector3(1.8, 0.6, 4.0), Vector3(0.0, 0.6, 0.0), paint)       # carroceria
	_box(Vector3(1.6, 0.55, 2.0), Vector3(0.0, 1.15, 0.35), glass)    # cabine
	_box(Vector3(0.35, 0.18, 0.08), Vector3(-0.6, 0.7, -2.0), head)   # farois
	_box(Vector3(0.35, 0.18, 0.08), Vector3(0.6, 0.7, -2.0), head)
	_box(Vector3(0.4, 0.16, 0.08), Vector3(-0.6, 0.75, 2.0), tail_mat)  # farolins
	_box(Vector3(0.4, 0.16, 0.08), Vector3(0.6, 0.75, 2.0), tail_mat)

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
			add_child(wheel)


## Tablier, volante e pilares: so se veem de dentro do carro
## (por fora ficam escondidos dentro da cabine).
func _build_interior() -> void:
	var dash := StandardMaterial3D.new()
	dash.albedo_color = Color(0.08, 0.08, 0.09)
	dash.roughness = 0.9
	_box(Vector3(1.6, 0.12, 0.35), Vector3(0.0, 1.0, -0.48), dash)    # tablier
	_box(Vector3(0.06, 0.55, 0.06), Vector3(-0.78, 1.15, -0.62), dash)  # pilares
	_box(Vector3(0.06, 0.55, 0.06), Vector3(0.78, 1.15, -0.62), dash)
	_box(Vector3(1.6, 0.06, 0.06), Vector3(0.0, 1.39, -0.62), dash)   # topo do vidro
	var wheel := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.15
	torus.outer_radius = 0.19
	wheel.mesh = torus
	wheel.position = Vector3(DRIVER_POS.x, 1.05, -0.3)
	wheel.rotation_degrees = Vector3(60.0, 0.0, 0.0)
	wheel.material_override = dash
	add_child(wheel)


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.far = 3000.0
	cam.fov = 70.0
	add_child(cam)
	_apply_view()
	cam.make_current()


func _apply_view() -> void:
	if driver_view:
		cam.near = 0.05
		cam.position = DRIVER_POS
		cam.rotation_degrees = Vector3(-3.0, 0.0, 0.0)
	else:
		cam.near = 0.3
		cam.position = CHASE_POS
		cam.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	look_yaw = 0.0


func _build_mirror() -> void:
	mirror_layer = CanvasLayer.new()
	mirror_layer.layer = 2
	add_child(mirror_layer)
	mirror_vp = SubViewport.new()
	mirror_vp.size = Vector2i(320, 80)
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	mirror_layer.add_child(mirror_vp)
	mirror_cam = Camera3D.new()
	mirror_cam.fov = 28.0
	mirror_cam.near = 0.3
	mirror_cam.far = 400.0
	mirror_vp.add_child(mirror_cam)
	mirror_cam.make_current()
	mirror_frame = ColorRect.new()
	mirror_frame.color = Color(0.05, 0.05, 0.06)
	mirror_frame.size = Vector2(328.0, 88.0)
	mirror_layer.add_child(mirror_frame)
	var img := TextureRect.new()
	img.texture = mirror_vp.get_texture()
	img.flip_h = true   # um espelho mostra tudo trocado da esquerda para a direita
	img.position = Vector2(4.0, 4.0)
	img.size = Vector2(320.0, 80.0)
	mirror_frame.add_child(img)


func _process(delta: float) -> void:
	# Teclas da camara (so reagem quando se carrega, nao enquanto se mantem).
	var c_down := Input.is_physical_key_pressed(KEY_C)
	if c_down and not c_was_down:
		driver_view = not driver_view
		_apply_view()
	c_was_down = c_down
	var m_down := Input.is_physical_key_pressed(KEY_M)
	if m_down and not m_was_down:
		mirror_on = not mirror_on
	m_was_down = m_down

	# Olhar a volta: Q esquerda, E direita, X para tras. Ao largar, volta a frente.
	var target := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		target = deg_to_rad(75.0)
	elif Input.is_physical_key_pressed(KEY_E):
		target = deg_to_rad(-75.0)
	elif Input.is_physical_key_pressed(KEY_X):
		target = deg_to_rad(175.0)
	look_yaw = lerp_angle(look_yaw, target, clampf(8.0 * delta, 0.0, 1.0))
	cam.rotation.y = look_yaw

	# Espelho: no centro, em cima, por baixo dos pontos. A camara dele fica
	# no tejadilho, virada para tras.
	mirror_frame.visible = mirror_on
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if mirror_on else SubViewport.UPDATE_DISABLED
	if mirror_on:
		var vp := get_viewport().get_visible_rect().size
		mirror_frame.position = Vector2(vp.x / 2.0 - 164.0, 54.0)
		var local := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 1.45, 1.0))
		mirror_cam.global_transform = global_transform * local


func _physics_process(delta: float) -> void:
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var down := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var handbrake := Input.is_physical_key_pressed(KEY_SPACE)

	var braking := false
	if up:
		braking = speed < 0.0
		speed += (brake_force if speed < 0.0 else acceleration) * delta
	elif down:
		braking = speed > 0.0
		speed -= (brake_force if speed > 0.0 else acceleration * 0.6) * delta
	else:
		speed = move_toward(speed, 0.0, friction * delta)
	if handbrake:
		braking = true
		speed = move_toward(speed, 0.0, brake_force * 1.5 * delta)
	speed = clampf(speed, -max_speed * 0.3, max_speed)
	tail_mat.emission_energy_multiplier = 4.0 if braking else 0.6

	var steer := 0.0
	if left:
		steer += 1.0
	if right:
		steer -= 1.0
	# So vira quando anda; vira menos a alta velocidade.
	var grip := clampf(speed / 4.0, -1.0, 1.0)
	var slow_down := 1.0 - 0.5 * clampf(absf(speed) / max_speed, 0.0, 1.0)
	rotation.y += steer * turn_rate * grip * slow_down * delta

	var forward := -global_transform.basis.z
	crash_cooldown = maxf(0.0, crash_cooldown - delta)
	var speed_before := absf(speed)
	velocity = forward * speed
	move_and_slide()
	if get_slide_collision_count() > 0 and speed_before > 4.0 and crash_cooldown <= 0.0:
		crashes += 1
		crash_cooldown = 1.0
	# Se bateu (ou encostou) a uma parede, perde a velocidade que nao conseguiu usar.
	var real_speed := get_real_velocity().dot(forward)
	if absf(real_speed) < absf(speed):
		speed = real_speed
	position.y = ground_y

	# A camara abre um pouco o campo de visao com a velocidade.
	var extra := 10.0 if driver_view else 18.0
	cam.fov = lerpf(cam.fov, 70.0 + extra * clampf(absf(speed) / max_speed, 0.0, 1.0), 4.0 * delta)
