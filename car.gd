extends CharacterBody3D
## Carro do jogador com conducao "a serio" (prototipo).
## O carro, a camara, o tablier e o espelho sao criados por codigo.
##
## TECLAS
##   W / seta cima ....... acelerar        S / seta baixo .... travar
##   A / D ou setas ....... virar (o volante roda aos poucos)
##   Shift (manter) ....... embraiagem
##   1 2 3 4 5 ............ mudancas       R = marcha-atras   N = ponto morto
##   I .................... ligar / desligar o motor (ignicao)
##   K .................... cinto de seguranca
##   Espaco ............... puxar / baixar o travao de mao
##   Z / X ................ pisca esquerdo / direito (desliga sozinho depois da curva)
##   G .................... caixa manual / automatica
##   Q / E (manter) ....... olhar para a esquerda / direita   B (manter) = olhar para tras
##   C .................... camara: dentro do carro / atras do carro
##   M .................... espelho retrovisor     H = mostrar todas as teclas

# ------------------------------------------------------------- motor e caixa
const IDLE_RPM: float = 850.0
const REDLINE: float = 6200.0
const STALL_RPM: float = 450.0
## Velocidade (m/s) a 1000 rpm em cada mudanca. Indice 0 = marcha-atras, 1..5.
const GEAR_SPEED: Array = [1.9, 2.0, 3.6, 5.4, 7.2, 9.0]
## Aceleracao maxima (m/s2) em cada mudanca, no pico do binario.
## Um carro normal faz 0-100 km/h em ~11 s: nada de arranques de foguete.
const GEAR_ACCEL: Array = [2.4, 2.9, 2.0, 1.4, 1.0, 0.75]

@export var ground_y: float = 0.3
@export var manual: bool = true
@export var wheelbase: float = 2.6

var speed: float = 0.0          # m/s, positivo = para a frente
var crashes: int = 0
var penalty: int = 0            # pontos perdidos por infracoes (o instrutor le isto)
var fines_eur: int = 0          # total de multas (euros)
var stalls: int = 0
var crash_cooldown: float = 0.0

var engine_on: bool = false
var rpm: float = 0.0
var gear: int = 0               # -1 = R, 0 = N, 1..5 (na automatica: 1 = D)
var auto_gear: int = 1
var auto_cooldown: float = 0.0
var clutch: bool = false
var handbrake: bool = true
var belt: bool = false
var blinker: int = 0            # -1 esquerda, 0 desligado, 1 direita
var blink_t: float = 0.0
var blink_was_on: bool = false
var blink_heading: float = 0.0
var blink_turned: bool = false
var throttle: float = 0.0
var brake: float = 0.0
var steer: float = 0.0          # angulo das rodas da frente (radianos)

# avisos
var warn_time: float = 0.0
var belt_warn_t: float = 0.0
var belt_penalized: bool = false
var hb_penalized: bool = false
var hint_t: float = 0.0
var neutral_t: float = 0.0

# ------------------------------------------------------------- camara
const DRIVER_POS := Vector3(-0.4, 1.3, 0.2)
var cam: Camera3D
var driver_view: bool = true
var look_yaw: float = 0.0

# espelho retrovisor
var mirror_vp: SubViewport
var mirror_cam: Camera3D
var mirror_frame: ColorRect
var mirror_on: bool = true

# ------------------------------------------------------------- pecas visiveis
var tail_mat: StandardMaterial3D
var blink_mat_l: StandardMaterial3D
var blink_mat_r: StandardMaterial3D
var wheel_spin: Node3D
var front_wheels: Array[Node3D] = []

# ------------------------------------------------------------- ecra (HUD)
var hud: CanvasLayer
var dash_bg: ColorRect
var gear_label: Label
var rpm_bg: ColorRect
var rpm_fill: ColorRect
var rpm_label: Label
var lamp_left: Label
var lamp_right: Label
var lamp_belt: Label
var lamp_hb: Label
var lamp_engine: Label
var mode_label: Label
var warn_label: Label
var check_label: Label
var help_panel: ColorRect

# ------------------------------------------------------------- som do motor
var audio: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var phase: float = 0.0
var lp: float = 0.0
var click_env: float = 0.0
var snd_vol: float = 0.0
var noise := RandomNumberGenerator.new()


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_build_collision()
	_build_body()
	_build_interior()
	_build_camera()
	_build_mirror()
	_build_hud()
	_build_sound()


func place_at(pos: Vector3, yaw: float) -> void:
	position = pos
	rotation.y = yaw
	speed = 0.0
	steer = 0.0
	velocity = Vector3.ZERO


## Mostra um aviso no ecra e (se pts > 0) tira pontos.
func warn(msg: String, pts: int) -> void:
	penalty += pts
	warn_label.text = msg + ("   (-%d pontos)" % pts if pts > 0 else "")
	warn_time = 4.5


## Multa (como no Codigo da Estrada): soma euros e tira pontos.
func fine(msg: String, euros: int, pts: int) -> void:
	fines_eur += euros
	warn(msg + "\nMulta: %d €" % euros, pts)


# =============================================================== construcao

func _build_collision() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, 4.0)
	cs.shape = box
	cs.position = Vector3(0.0, 0.9, 0.0)
	add_child(cs)


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	if parent == null:
		add_child(mi)
	else:
		parent.add_child(mi)
	return mi


func _mat(c: Color, metal: float = 0.0, rough: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(c)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func _build_body() -> void:
	var paint := _mat(Color(0.75, 0.08, 0.08), 0.4, 0.35)
	var glass := _mat(Color(0.12, 0.17, 0.22), 0.2, 0.1)
	var rubber := _mat(Color(0.05, 0.05, 0.06))
	var chrome := _mat(Color(0.7, 0.7, 0.72), 0.8, 0.25)
	var plate := _mat(Color(0.95, 0.95, 0.95))
	var eu_blue := _mat(Color(0.05, 0.2, 0.6))
	var head := _glow(Color(1.0, 0.97, 0.8), 2.0)
	tail_mat = _glow(Color(0.9, 0.05, 0.05), 0.6)
	blink_mat_l = _glow(Color(1.0, 0.55, 0.0), 0.0)
	blink_mat_r = _glow(Color(1.0, 0.55, 0.0), 0.0)

	_box(Vector3(1.8, 0.6, 4.0), Vector3(0.0, 0.6, 0.0), paint)        # carrocaria
	_box(Vector3(1.6, 0.55, 2.0), Vector3(0.0, 1.15, 0.35), glass)     # cabine
	_box(Vector3(1.82, 0.1, 4.02), Vector3(0.0, 0.34, 0.0), rubber)    # embaladeiras
	_box(Vector3(1.84, 0.14, 0.12), Vector3(0.0, 0.42, -2.02), chrome) # para-choques
	_box(Vector3(1.84, 0.14, 0.12), Vector3(0.0, 0.42, 2.02), chrome)
	_box(Vector3(0.35, 0.18, 0.08), Vector3(-0.6, 0.7, -2.0), head)    # farois
	_box(Vector3(0.35, 0.18, 0.08), Vector3(0.6, 0.7, -2.0), head)
	_box(Vector3(0.4, 0.16, 0.08), Vector3(-0.6, 0.75, 2.0), tail_mat) # farolins
	_box(Vector3(0.4, 0.16, 0.08), Vector3(0.6, 0.75, 2.0), tail_mat)
	_box(Vector3(0.14, 0.1, 0.1), Vector3(-0.86, 0.7, -1.98), blink_mat_l)  # piscas
	_box(Vector3(0.14, 0.1, 0.1), Vector3(0.86, 0.7, -1.98), blink_mat_r)
	_box(Vector3(0.14, 0.1, 0.1), Vector3(-0.86, 0.75, 1.98), blink_mat_l)
	_box(Vector3(0.14, 0.1, 0.1), Vector3(0.86, 0.75, 1.98), blink_mat_r)
	_box(Vector3(0.22, 0.14, 0.08), Vector3(-0.98, 1.05, -0.55), paint)    # espelhos laterais
	_box(Vector3(0.22, 0.14, 0.08), Vector3(0.98, 1.05, -0.55), paint)
	for z in [-2.05, 2.05]:                                                # matriculas
		_box(Vector3(0.52, 0.12, 0.02), Vector3(0.0, 0.55, z), plate)
		_box(Vector3(0.06, 0.12, 0.025), Vector3(-0.23, 0.55, z), eu_blue)

	for x in [-0.95, 0.95]:
		for z in [-1.3, 1.3]:
			var pivot := Node3D.new()
			pivot.position = Vector3(x, 0.35, z)
			add_child(pivot)
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.35
			cyl.bottom_radius = 0.35
			cyl.height = 0.25
			wheel.mesh = cyl
			wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			wheel.material_override = rubber
			pivot.add_child(wheel)
			var hub := MeshInstance3D.new()
			var hc := CylinderMesh.new()
			hc.top_radius = 0.2
			hc.bottom_radius = 0.2
			hc.height = 0.27
			hub.mesh = hc
			hub.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			hub.material_override = chrome
			pivot.add_child(hub)
			if z < 0.0:
				front_wheels.append(pivot)


## Tablier, volante e pilares: so se veem de dentro do carro
## (por fora ficam escondidos dentro da cabine).
func _build_interior() -> void:
	var dash := _mat(Color(0.08, 0.08, 0.09), 0.0, 0.9)
	var grey := _mat(Color(0.25, 0.25, 0.27))
	_box(Vector3(1.6, 0.12, 0.35), Vector3(0.0, 1.0, -0.48), dash)     # tablier
	_box(Vector3(0.06, 0.55, 0.06), Vector3(-0.78, 1.15, -0.62), dash) # pilares
	_box(Vector3(0.06, 0.55, 0.06), Vector3(0.78, 1.15, -0.62), dash)
	_box(Vector3(1.6, 0.06, 0.06), Vector3(0.0, 1.39, -0.62), dash)    # topo do vidro
	_box(Vector3(0.24, 0.07, 0.03), Vector3(0.0, 1.33, -0.55), dash)   # espelho interior
	var pivot := Node3D.new()
	pivot.position = Vector3(DRIVER_POS.x, 1.05, -0.3)
	pivot.rotation_degrees = Vector3(60.0, 0.0, 0.0)
	add_child(pivot)
	wheel_spin = Node3D.new()
	pivot.add_child(wheel_spin)
	var wheel := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.15
	torus.outer_radius = 0.19
	wheel.mesh = torus
	wheel.material_override = dash
	wheel_spin.add_child(wheel)
	# raio do volante: deixa ver quando o volante esta rodado
	_box(Vector3(0.32, 0.02, 0.04), Vector3.ZERO, grey, wheel_spin)
	_box(Vector3(0.04, 0.02, 0.17), Vector3(0.0, 0.0, 0.085), grey, wheel_spin)


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.far = 3000.0
	cam.fov = 70.0
	add_child(cam)
	_apply_view()
	cam.make_current()


func _apply_view() -> void:
	look_yaw = 0.0
	if driver_view:
		cam.top_level = false
		cam.near = 0.05
		cam.position = DRIVER_POS
		cam.rotation_degrees = Vector3(-3.0, 0.0, 0.0)
	else:
		cam.near = 0.3
		cam.top_level = true
		cam.global_position = global_transform * Vector3(0.0, 3.2, 7.5)


func _build_mirror() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	mirror_vp = SubViewport.new()
	mirror_vp.size = Vector2i(320, 80)
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	layer.add_child(mirror_vp)
	mirror_cam = Camera3D.new()
	mirror_cam.fov = 28.0
	mirror_cam.near = 0.3
	mirror_cam.far = 400.0
	mirror_vp.add_child(mirror_cam)
	mirror_cam.make_current()
	mirror_frame = ColorRect.new()
	mirror_frame.color = Color(0.05, 0.05, 0.06)
	mirror_frame.size = Vector2(328.0, 88.0)
	layer.add_child(mirror_frame)
	var img := TextureRect.new()
	img.texture = mirror_vp.get_texture()
	img.flip_h = true   # um espelho mostra tudo trocado da esquerda para a direita
	img.position = Vector2(4.0, 4.0)
	img.size = Vector2(320.0, 80.0)
	mirror_frame.add_child(img)


func _label(size: int, parent: Node) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	l.add_theme_constant_override("outline_size", 6)
	parent.add_child(l)
	return l


func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 3
	add_child(hud)

	# Painel de instrumentos (canto inferior direito)
	dash_bg = ColorRect.new()
	dash_bg.color = Color(0.03, 0.03, 0.04, 0.72)
	dash_bg.size = Vector2(300.0, 118.0)
	hud.add_child(dash_bg)
	gear_label = _label(58, dash_bg)
	gear_label.position = Vector2(14.0, 4.0)
	rpm_bg = ColorRect.new()
	rpm_bg.color = Color(0.2, 0.2, 0.22)
	rpm_bg.position = Vector2(80.0, 18.0)
	rpm_bg.size = Vector2(205.0, 14.0)
	dash_bg.add_child(rpm_bg)
	rpm_fill = ColorRect.new()
	rpm_fill.color = Color(0.3, 0.8, 0.4)
	rpm_fill.size = Vector2(0.0, 14.0)
	rpm_bg.add_child(rpm_fill)
	rpm_label = _label(16, dash_bg)
	rpm_label.position = Vector2(80.0, 34.0)
	mode_label = _label(14, dash_bg)
	mode_label.position = Vector2(200.0, 34.0)
	lamp_left = _label(22, dash_bg)
	lamp_left.text = "<<"
	lamp_left.position = Vector2(12.0, 80.0)
	lamp_belt = _label(16, dash_bg)
	lamp_belt.text = "CINTO"
	lamp_belt.position = Vector2(52.0, 84.0)
	lamp_hb = _label(16, dash_bg)
	lamp_hb.text = "(P)"
	lamp_hb.position = Vector2(118.0, 84.0)
	lamp_engine = _label(16, dash_bg)
	lamp_engine.text = "MOTOR"
	lamp_engine.position = Vector2(162.0, 84.0)
	lamp_right = _label(22, dash_bg)
	lamp_right.text = ">>"
	lamp_right.position = Vector2(258.0, 80.0)

	warn_label = _label(26, hud)
	warn_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.2))
	warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	check_label = _label(20, hud)
	check_label.position = Vector2(24.0, 170.0)

	help_panel = ColorRect.new()
	help_panel.color = Color(0.0, 0.0, 0.0, 0.8)
	help_panel.size = Vector2(560.0, 470.0)
	help_panel.visible = false
	hud.add_child(help_panel)
	var ht := _label(18, help_panel)
	ht.position = Vector2(20.0, 14.0)
	ht.text = "TECLAS  (H para fechar)\n\n" \
		+ "W / seta cima: acelerar        S / seta baixo: travar\n" \
		+ "A / D ou setas: virar o volante\n" \
		+ "Shift (manter): embraiagem\n" \
		+ "1 2 3 4 5: mudanças    R: marcha-atrás    N: ponto morto\n" \
		+ "I: ligar / desligar o motor\n" \
		+ "K: cinto de segurança\n" \
		+ "Espaço: puxar / baixar o travão de mão\n" \
		+ "Z / X: pisca esquerdo / direito\n" \
		+ "G: caixa manual / automática\n" \
		+ "Q / E (manter): olhar para os lados   B: olhar para trás\n" \
		+ "C: câmara (dentro / atrás do carro)   M: espelho\n" \
		+ "P: novo percurso    T: repor o carro na estrada\n\n" \
		+ "Para mudar de mudança: carrega Shift, carrega no\n" \
		+ "número e só depois larga o Shift.\n" \
		+ "Na automática: 1 = D (andar), R = trás, N = parado."


func _build_sound() -> void:
	noise.randomize()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.15
	audio = AudioStreamPlayer.new()
	audio.stream = gen
	audio.volume_db = -6.0
	add_child(audio)
	audio.play()
	playback = audio.get_stream_playback() as AudioStreamGeneratorPlayback


# =============================================================== teclas

func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_I:
			_toggle_engine()
		KEY_K:
			belt = not belt
			if belt:
				belt_penalized = false
			warn_label.text = "Cinto posto." if belt else "Cinto tirado."
			warn_time = 1.5
		KEY_SPACE:
			handbrake = not handbrake
			hb_penalized = false
		KEY_Z:
			_set_blinker(-1)
		KEY_X:
			_set_blinker(1)
		KEY_G:
			manual = not manual
			gear = 0
			auto_gear = 1
			warn("Caixa " + ("manual" if manual else "automática") + ". Está em ponto morto (N).", 0)
		KEY_N:
			_shift_to(0)
		KEY_R:
			_shift_to(-1)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			_shift_to(int(k.physical_keycode) - int(KEY_1) + 1)
		KEY_C:
			driver_view = not driver_view
			_apply_view()
		KEY_M:
			mirror_on = not mirror_on
		KEY_H:
			help_panel.visible = not help_panel.visible


func _toggle_engine() -> void:
	if engine_on:
		engine_on = false
		warn("Motor desligado.", 0)
		return
	if gear != 0 and (not manual or not clutch):
		warn("Para ligar o motor: ponto morto (N) ou embraiagem (Shift) carregada.", 0)
		return
	engine_on = true
	rpm = IDLE_RPM * 1.6
	warn("Motor ligado.", 0)


func _shift_to(g: int) -> void:
	if g == -1 and speed > 1.0:
		warn("Pare o carro antes de engatar a marcha-atrás.", 0)
		return
	if g >= 1 and speed < -1.0:
		warn("Pare o carro antes de engatar para a frente.", 0)
		return
	if not manual:
		gear = mini(g, 1)
		auto_gear = 1
		return
	if not clutch:
		warn("Krrr! Carregue na embraiagem (Shift) para mudar de mudança.", 0)
		return
	gear = g


func _set_blinker(side: int) -> void:
	blinker = 0 if blinker == side else side
	blink_heading = rotation.y
	blink_turned = false
	blink_t = 0.0


# =============================================================== fisica

func _torque(r: float) -> float:
	# Binario simplificado: fraco em baixo, maximo entre 2500 e 4500 rpm.
	if r < 2500.0:
		return lerpf(0.55, 1.0, clampf((r - 800.0) / 1700.0, 0.0, 1.0))
	if r < 4500.0:
		return 1.0
	return lerpf(1.0, 0.7, clampf((r - 4500.0) / 1700.0, 0.0, 1.0))


func _stall(reason: String) -> void:
	engine_on = false
	rpm = 0.0
	stalls += 1
	warn("O motor foi abaixo! " + reason + "\nShift + N e depois I para voltar a ligar.", 5)


func _physics_process(delta: float) -> void:
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var down := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	clutch = manual and Input.is_physical_key_pressed(KEY_SHIFT)

	# Pedais: o acelerador e o travao entram aos poucos (teclado = tudo ou nada).
	throttle = move_toward(throttle, 1.0 if up else 0.0, (1.4 if up else 4.0) * delta)
	if down:
		brake = move_toward(maxf(brake, 0.3), 1.0, 1.6 * delta)
	else:
		brake = 0.0

	# ---- motor e caixa
	var g_eff := gear
	if not manual and gear == 1:
		g_eff = auto_gear
	var dir_sign := -1.0 if g_eff == -1 else 1.0
	var idx := 0 if g_eff == -1 else g_eff
	var accel := 0.0
	var connected := engine_on and g_eff != 0 and not clutch
	if connected:
		var ratio: float = GEAR_SPEED[idx]
		var max_acc: float = GEAR_ACCEL[idx]
		var wheel_rpm := speed * dir_sign / ratio * 1000.0
		var low_gear := g_eff == 1 or g_eff == -1 or not manual
		if manual and not low_gear and wheel_rpm < STALL_RPM:
			_stall("Mudança demasiado alta para esta velocidade.")
		elif manual and wheel_rpm < 250.0 and (handbrake or brake > 0.5) and throttle < 0.5:
			_stall("Parou sem carregar na embraiagem (Shift).")
		else:
			if wheel_rpm < IDLE_RPM and low_gear:
				# A embraiagem "patina": o motor fica ao ralenti e o carro anda devagar.
				rpm = IDLE_RPM + throttle * 900.0
				accel = dir_sign * (0.9 + max_acc * _torque(rpm) * throttle)
			else:
				rpm = maxf(wheel_rpm, STALL_RPM)
				if rpm >= REDLINE:
					accel = 0.0
				else:
					accel = dir_sign * max_acc * _torque(rpm) * throttle
				# travao-motor quando se tira o pe do acelerador
				var eb := (0.25 + 0.5 * rpm / REDLINE) * max_acc / 2.0
				accel -= dir_sign * eb * (1.0 - throttle)
		if not manual:
			auto_cooldown = maxf(0.0, auto_cooldown - delta)
			if auto_cooldown <= 0.0:
				if rpm > 2400.0 + throttle * 2200.0 and auto_gear < 5:
					auto_gear += 1
					auto_cooldown = 0.8
				elif rpm < 1300.0 and auto_gear > 1:
					auto_gear -= 1
					auto_cooldown = 0.8
	elif engine_on:
		# Embraiagem carregada ou ponto morto: o motor roda "no ar".
		var free_rpm := IDLE_RPM + throttle * (REDLINE - 300.0 - IDLE_RPM)
		rpm = move_toward(rpm, free_rpm, (5000.0 if throttle > 0.0 else 2500.0) * delta)
	else:
		rpm = move_toward(rpm, 0.0, 3000.0 * delta)

	# ---- velocidade: motor, atrito, ar, travoes
	speed += accel * delta
	var resist := 0.12 + 0.00045 * speed * speed
	var brake_dec := brake * 7.5 + (3.5 if handbrake else 0.0)
	speed = move_toward(speed, 0.0, (resist + brake_dec) * delta)
	tail_mat.emission_energy_multiplier = 4.0 if brake > 0.0 or handbrake else 0.6

	# ---- direcao: o volante roda aos poucos e o carro vira conforme a velocidade
	var steer_in := 0.0
	if left:
		steer_in += 1.0
	if right:
		steer_in -= 1.0
	var max_steer := deg_to_rad(32.0) * (1.0 - 0.85 * clampf(absf(speed) / 22.0, 0.0, 1.0))
	steer = move_toward(steer, steer_in * max_steer, (0.9 if steer_in != 0.0 else 1.4) * delta)
	rotation.y += speed / wheelbase * tan(steer) * delta
	for fw in front_wheels:
		fw.rotation.y = steer
	wheel_spin.rotation.y = steer * 12.0

	# ---- mover e colisoes
	var forward := -global_transform.basis.z
	crash_cooldown = maxf(0.0, crash_cooldown - delta)
	var speed_before := absf(speed)
	velocity = forward * speed
	move_and_slide()
	if get_slide_collision_count() > 0 and speed_before > 4.0 and crash_cooldown <= 0.0:
		crashes += 1
		crash_cooldown = 1.0
	var real_speed := get_real_velocity().dot(forward)
	if absf(real_speed) < absf(speed):
		speed = real_speed
	position.y = ground_y

	_check_rules(delta, up)

	var extra := 10.0 if driver_view else 18.0
	cam.fov = lerpf(cam.fov, 70.0 + extra * clampf(absf(speed) / 25.0, 0.0, 1.0), 4.0 * delta)


func _check_rules(delta: float, up: bool) -> void:
	# Cinto
	belt_warn_t = maxf(0.0, belt_warn_t - delta)
	if not belt and absf(speed) > 2.0 and belt_warn_t <= 0.0:
		warn("Ponha o cinto de segurança! (K)", 0 if belt_penalized else 10)
		belt_penalized = true
		belt_warn_t = 15.0
	# Travao de mao a andar
	if handbrake and absf(speed) > 1.5 and not hb_penalized:
		warn("Está a andar com o travão de mão puxado! (Espaço)", 5)
		hb_penalized = true
	# Ajudas para quem esta a aprender (sem tirar pontos)
	hint_t = maxf(0.0, hint_t - delta)
	if up and hint_t <= 0.0 and absf(speed) < 0.5:
		if not engine_on:
			warn("O motor está desligado. Ligue com I (em ponto morto).", 0)
			hint_t = 4.0
		elif gear == 0:
			neutral_t += delta
			if neutral_t > 1.0:
				warn("Está em ponto morto. " + ("Shift + 1 para engatar a 1.ª" if manual else "Carregue 1 para D"), 0)
				hint_t = 4.0
				neutral_t = 0.0
		elif handbrake:
			warn("Baixe o travão de mão (Espaço) para arrancar.", 0)
			hint_t = 4.0
		elif clutch:
			warn("Largue a embraiagem (Shift) para o carro andar.", 0)
			hint_t = 4.0
	# Pisca: desliga sozinho depois de fazer a curva
	if blinker != 0:
		if absf(angle_difference(blink_heading, rotation.y)) > deg_to_rad(55.0):
			blink_turned = true
		if blink_turned and absf(steer) < deg_to_rad(3.0):
			blinker = 0


# =============================================================== ecra, camara, som

func _process(delta: float) -> void:
	var vp := get_viewport().get_visible_rect().size

	# ---- camara: olhar a volta (Q / E / B) e acompanhar a curva com o olhar
	var target := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		target = deg_to_rad(75.0)
	elif Input.is_physical_key_pressed(KEY_E):
		target = deg_to_rad(-75.0)
	elif Input.is_physical_key_pressed(KEY_B):
		target = deg_to_rad(175.0)
	else:
		target = steer * 0.8
	look_yaw = lerp_angle(look_yaw, target, clampf(6.0 * delta, 0.0, 1.0))
	if driver_view:
		cam.rotation = Vector3(deg_to_rad(-3.0), look_yaw, 0.0)
	else:
		# Camara de fora: segue o carro com algum atraso (nao roda "colada").
		var want := global_transform * Vector3(0.0, 3.2, 7.5)
		cam.global_position = cam.global_position.lerp(want, clampf(4.0 * delta, 0.0, 1.0))
		cam.look_at(global_transform * Vector3(0.0, 1.2, -4.0), Vector3.UP)
		cam.rotate_object_local(Vector3.UP, look_yaw)

	# ---- espelho
	var mirror_visible := mirror_on and driver_view
	mirror_frame.visible = mirror_visible
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if mirror_visible else SubViewport.UPDATE_DISABLED
	if mirror_visible:
		mirror_frame.position = Vector2(vp.x / 2.0 - 164.0, 54.0)
		var local := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 1.45, 1.0))
		mirror_cam.global_transform = global_transform * local

	# ---- piscas (luz e "tic-tac")
	blink_t += delta
	var blink_on := blinker != 0 and fmod(blink_t, 0.7) < 0.35
	if blink_on != blink_was_on and blinker != 0:
		click_env = 1.0
	blink_was_on = blink_on
	blink_mat_l.emission_energy_multiplier = 3.0 if blink_on and blinker == -1 else 0.0
	blink_mat_r.emission_energy_multiplier = 3.0 if blink_on and blinker == 1 else 0.0

	# ---- painel
	dash_bg.position = Vector2(vp.x - 320.0, vp.y - 138.0)
	var gtxt := "N"
	if gear == -1:
		gtxt = "R"
	elif gear >= 1:
		gtxt = ("D" + str(auto_gear)) if not manual else str(gear)
	gear_label.text = gtxt
	var frac := clampf(rpm / REDLINE, 0.0, 1.0)
	rpm_fill.size = Vector2(205.0 * frac, 14.0)
	rpm_fill.color = Color(0.9, 0.2, 0.15) if rpm > 5300.0 else Color(0.3, 0.8, 0.4)
	rpm_label.text = "%d rpm" % int(rpm)
	mode_label.text = ("MANUAL" if manual else "AUTOMÁTICA") + (" [E]" if clutch else "")
	var dim := Color(0.35, 0.35, 0.38)
	var red := Color(1.0, 0.25, 0.2)
	var green := Color(0.3, 1.0, 0.4)
	lamp_left.add_theme_color_override("font_color", green if blink_on and blinker == -1 else dim)
	lamp_right.add_theme_color_override("font_color", green if blink_on and blinker == 1 else dim)
	lamp_belt.add_theme_color_override("font_color", dim if belt else red)
	lamp_hb.add_theme_color_override("font_color", red if handbrake else dim)
	lamp_engine.add_theme_color_override("font_color", dim if engine_on else red)

	# ---- avisos
	warn_time = maxf(0.0, warn_time - delta)
	warn_label.visible = warn_time > 0.0
	warn_label.size = Vector2(vp.x, 80.0)
	warn_label.position = Vector2(0.0, 150.0)

	# ---- lista "antes de arrancar" (so quando o carro esta parado)
	var ready_to_go := belt and engine_on and gear != 0 and not handbrake
	if absf(speed) < 0.5 and not ready_to_go:
		var t := "ANTES DE ARRANCAR\n"
		t += ("[x] " if belt else "[  ] ") + "Cinto (K)\n"
		if manual:
			t += ("[x] " if engine_on else "[  ] ") + "Motor: Shift + I\n"
			t += ("[x] " if gear != 0 else "[  ] ") + "Mudança: Shift + 1\n"
		else:
			t += ("[x] " if engine_on else "[  ] ") + "Motor: I\n"
			t += ("[x] " if gear != 0 else "[  ] ") + "Engatar D: 1\n"
		t += ("[x] " if not handbrake else "[  ] ") + "Baixar travão de mão (Espaço)\n"
		t += "Depois: pisca (Z / X), largar Shift, acelerar (W)\nH = ver todas as teclas"
		check_label.text = t
		check_label.visible = true
	else:
		check_label.visible = false

	_fill_audio()


func _fill_audio() -> void:
	if playback == null:
		return
	var n := playback.get_frames_available()
	var target_vol := 0.0
	if engine_on:
		target_vol = 0.12 + 0.22 * throttle
	var hz := maxf(rpm, 1.0) / 60.0 * 2.0   # motor de 4 cilindros: 2 explosoes por volta
	var inc := hz / 22050.0
	for i in range(n):
		snd_vol += (target_vol - snd_vol) * 0.002
		phase = fmod(phase + inc, 1.0)
		var s := (phase * 2.0 - 1.0) * 0.6 + sin(phase * TAU * 2.0) * 0.3
		s += noise.randf_range(-0.15, 0.15) * throttle
		lp += (s - lp) * 0.18
		var out := lp * snd_vol
		if click_env > 0.001:
			out += noise.randf_range(-1.0, 1.0) * click_env * 0.25
			click_env *= 0.993
		playback.push_frame(Vector2(out, out))
