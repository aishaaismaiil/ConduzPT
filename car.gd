extends CharacterBody3D
## Carro da jogadora com conducao "a serio" (prototipo).
## O carro, a camara, o tablier e o espelho sao criados por codigo (modelos em car_mesh.gd).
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
##   Enter (manter) ....... buzina
##   G .................... caixa manual / automatica
##   Q / E (manter) ....... olhar para a esquerda / direita   B (manter) = olhar para tras
##   C .................... camara: dentro do carro / atras do carro
##   M .................... espelho retrovisor     H = mostrar todas as teclas

const CarMesh := preload("res://car_mesh.gd")

# ------------------------------------------------------------- motor e caixa
const IDLE_RPM: float = 850.0
const REDLINE: float = 6200.0
const STALL_RPM: float = 450.0
## Velocidade (m/s) a 1000 rpm em cada mudanca. Indice 0 = marcha-atras, 1..5.
const GEAR_SPEED: Array = [1.9, 2.0, 3.6, 5.4, 7.2, 9.0]
## Aceleracao maxima (m/s2) em cada mudanca, no pico do binario.
const GEAR_ACCEL: Array = [2.4, 2.9, 2.0, 1.4, 1.0, 0.75]
## Aderencia lateral maxima dos pneus (m/s2). Acima disto o carro "foge" de frente.
const GRIP: float = 7.2

@export var ground_y: float = 0.3
@export var manual: bool = true
@export var wheelbase: float = 2.8

var guide: Node                 # o instrutor (posto pelo city_loader): diz o piso da rua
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
var horn: bool = false
var slip: float = 0.0           # 0..1: pneus a chiar
var on_cobbles: bool = false

# Suspensao (so visual): a carrocaria inclina ao travar, acelerar e curvar.
var prev_speed: float = 0.0
var pitch: float = 0.0
var pitch_v: float = 0.0
var roll: float = 0.0
var roll_v: float = 0.0
var lat_acc: float = 0.0

# avisos
var warn_time: float = 0.0
var belt_warn_t: float = 0.0
var belt_penalized: bool = false
var hb_penalized: bool = false
var hint_t: float = 0.0
var neutral_t: float = 0.0

# ------------------------------------------------------------- camara
const DRIVER_POS := Vector3(-0.38, 1.2, 0.35)
var cam: Camera3D
var driver_view: bool = true
var look_yaw: float = 0.0
var shake_t: float = 0.0

# espelho retrovisor
var mirror_vp: SubViewport
var mirror_cam: Camera3D
var mirror_frame: ColorRect
var mirror_on: bool = true
var mirror_allowed: bool = true   # o gestor de qualidade desliga-o nos graficos "Baixa"
var mirror_frame_n: int = 0

# ------------------------------------------------------------- pecas visiveis
var body: Node3D                # carrocaria + interior + camara (inclina)
var tail_mat: StandardMaterial3D
var blink_mat_l: StandardMaterial3D
var blink_mat_r: StandardMaterial3D
var wheel_spin: Node3D          # volante
var front_wheels: Array[Node3D] = []
var spinners: Array[Node3D] = []
var speed_needle: Node3D
var rpm_needle: Node3D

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

# ------------------------------------------------------------- som
const MIX_RATE: float = 22050.0
var audio: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var ph_engine: float = 0.0
var ph_sub: float = 0.0
var ph_squeal: float = 0.0
var ph_horn1: float = 0.0
var ph_horn2: float = 0.0
var lp_engine: float = 0.0
var lp_wind: float = 0.0
var lp_road: float = 0.0
var click_env: float = 0.0
var snd_vol: float = 0.0
var noise := RandomNumberGenerator.new()


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	noise.randomize()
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
	prev_speed = 0.0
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
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.8, 1.3, 4.4)
	cs.shape = bx
	cs.position = Vector3(0.0, 0.8, 0.0)
	add_child(cs)


func _box(size: Vector3, pos: Vector3, m: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = m
	parent.add_child(mi)
	return mi


func _build_body() -> void:
	body = Node3D.new()
	add_child(body)
	var info: Dictionary = CarMesh.build_car(CarMesh.SEDAN, Color(0.55, 0.04, 0.05), Color(0.55, 0.04, 0.05), false)
	var mi := MeshInstance3D.new()
	mi.mesh = info["mesh"]
	body.add_child(mi)
	var mats: Dictionary = info["mats"]
	tail_mat = mats["tail"]
	blink_mat_l = mats["blink_l"]
	blink_mat_r = mats["blink_r"]
	# Rodas: ficam fora da carrocaria (nao inclinam), giram e as da frente viram.
	var wz: float = info["wheel_z"]
	var wheel_mesh: ArrayMesh = CarMesh.build_wheel()
	for sx in [-1.0, 1.0]:
		for z in [-wz, wz]:
			var pivot := Node3D.new()
			pivot.position = Vector3(0.80 * float(sx), CarMesh.WHEEL_R, float(z))
			add_child(pivot)
			var spin := Node3D.new()
			pivot.add_child(spin)
			var wm := MeshInstance3D.new()
			wm.mesh = wheel_mesh
			if float(sx) < 0.0:
				wm.rotation.y = PI   # a jante fica sempre virada para fora
			spin.add_child(wm)
			spinners.append(spin)
			if float(z) < 0.0:
				front_wheels.append(pivot)


## Interior: tablier, painel com ponteiros, volante, forro do tejadilho, portas e pilares.
## So se ve de dentro (por fora, os vidros escuros escondem-no).
func _build_interior() -> void:
	var dash := CarMesh.mat(Color(0.07, 0.07, 0.08), 0.0, 0.85)
	var grey := CarMesh.mat(Color(0.22, 0.22, 0.24), 0.0, 0.8)
	var liner := CarMesh.mat(Color(0.55, 0.53, 0.50), 0.0, 0.95)
	_box(Vector3(1.6, 0.14, 0.5), Vector3(0.0, 0.91, -0.33), dash, body)         # tablier
	_box(Vector3(0.36, 0.09, 0.16), Vector3(DRIVER_POS.x, 1.04, -0.3), dash, body)  # pala do painel
	_box(Vector3(1.4, 0.03, 1.0), Vector3(0.0, 1.39, 0.45), liner, body)          # forro do tejadilho
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.04, 0.42, 1.9), Vector3(0.83 * sx, 0.72, 0.45), grey, body)  # portas
		# pilares da frente, inclinados como o para-brisas
		var p := _box(Vector3(0.07, 0.8, 0.07), Vector3(0.76 * sx, 1.16, -0.39), dash, body)
		p.rotation.x = deg_to_rad(50.0)
	_box(Vector3(0.24, 0.07, 0.03), Vector3(0.0, 1.33, -0.05), dash, body)       # espelho interior
	_box(Vector3(0.3, 0.06, 0.6), Vector3(0.0, 0.7, 0.2), grey, body)            # consola
	# Volante
	var pivot := Node3D.new()
	pivot.position = Vector3(DRIVER_POS.x, 0.98, -0.1)
	pivot.rotation_degrees = Vector3(62.0, 0.0, 0.0)
	body.add_child(pivot)
	wheel_spin = Node3D.new()
	pivot.add_child(wheel_spin)
	var wheel := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.16
	torus.outer_radius = 0.195
	wheel.mesh = torus
	wheel.material_override = dash
	wheel_spin.add_child(wheel)
	_box(Vector3(0.33, 0.02, 0.045), Vector3.ZERO, grey, wheel_spin)
	_box(Vector3(0.045, 0.02, 0.17), Vector3(0.0, 0.0, 0.085), grey, wheel_spin)
	_box(Vector3(0.09, 0.04, 0.09), Vector3.ZERO, dash, wheel_spin)
	# Painel de instrumentos: velocimetro e conta-rotacoes com ponteiros a serio
	speed_needle = _dial(Vector3(DRIVER_POS.x - 0.085, 1.0, -0.33))
	rpm_needle = _dial(Vector3(DRIVER_POS.x + 0.085, 1.0, -0.33))


## Um mostrador redondo virado para a condutora. Devolve o eixo do ponteiro.
func _dial(pos: Vector3) -> Node3D:
	var d := Node3D.new()
	d.position = pos
	d.rotation.x = deg_to_rad(-18.0)
	body.add_child(d)
	var rim := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 0.068
	rc.bottom_radius = 0.068
	rc.height = 0.01
	rim.mesh = rc
	rim.rotation.x = PI / 2.0
	rim.material_override = CarMesh.mat(Color(0.6, 0.6, 0.62), 0.8, 0.3)
	d.add_child(rim)
	var face := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 0.06
	fc.bottom_radius = 0.06
	fc.height = 0.012
	face.mesh = fc
	face.rotation.x = PI / 2.0
	face.position = Vector3(0.0, 0.0, 0.002)
	face.material_override = CarMesh.mat(Color(0.02, 0.02, 0.025), 0.0, 0.6)
	d.add_child(face)
	# marcas brancas a volta (de 135 a -135 graus)
	var tick_mat := CarMesh.glow(Color(0.9, 0.9, 0.9), 0.8)
	for i in range(9):
		var a := deg_to_rad(135.0 - 270.0 * float(i) / 8.0)
		var t := _box(Vector3(0.004, 0.012, 0.002), Vector3(-sin(a) * 0.05, cos(a) * 0.05, 0.01), tick_mat, d)
		t.rotation.z = a
	var needle_axis := Node3D.new()
	needle_axis.position = Vector3(0.0, 0.0, 0.012)
	d.add_child(needle_axis)
	_box(Vector3(0.004, 0.05, 0.003), Vector3(0.0, 0.022, 0.0), CarMesh.glow(Color(1.0, 0.35, 0.05), 2.0), needle_axis)
	return needle_axis


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.far = 1500.0
	cam.fov = 72.0
	body.add_child(cam)
	_apply_view()
	cam.make_current()


func _apply_view() -> void:
	look_yaw = 0.0
	if driver_view:
		cam.top_level = false
		cam.near = 0.1
		cam.position = DRIVER_POS
		cam.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	else:
		cam.near = 0.3
		cam.top_level = true
		cam.global_position = global_transform * Vector3(0.0, 3.0, 7.5)


func _build_mirror() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	mirror_vp = SubViewport.new()
	mirror_vp.size = Vector2i(256, 64)
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	layer.add_child(mirror_vp)
	mirror_cam = Camera3D.new()
	mirror_cam.fov = 26.0
	mirror_cam.near = 0.3
	mirror_cam.far = 250.0
	mirror_vp.add_child(mirror_cam)
	mirror_cam.make_current()
	mirror_frame = ColorRect.new()
	mirror_frame.color = Color(0.05, 0.05, 0.06)
	mirror_frame.size = Vector2(328.0, 88.0)
	layer.add_child(mirror_frame)
	var img := TextureRect.new()
	img.texture = mirror_vp.get_texture()
	img.flip_h = true   # um espelho mostra tudo trocado da esquerda para a direita
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_SCALE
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
	help_panel.size = Vector2(580.0, 500.0)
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
		+ "Z / X: pisca esquerdo / direito    Enter: buzina\n" \
		+ "G: caixa manual / automática\n" \
		+ "Q / E (manter): olhar para os lados   B: olhar para trás\n" \
		+ "C: câmara (dentro / atrás do carro)   M: espelho\n" \
		+ "F: qualidade dos gráficos (Auto / Baixa / Média / Alta)\n" \
		+ "P: novo percurso    T: repor o carro na estrada\n\n" \
		+ "Para mudar de mudança: carrega Shift, carrega no\n" \
		+ "número e só depois larga o Shift.\n" \
		+ "Na automática: 1 = D (andar), R = trás, N = parado."


func _build_sound() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.12
	audio = AudioStreamPlayer.new()
	audio.stream = gen
	audio.volume_db = -5.0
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
	horn = Input.is_physical_key_pressed(KEY_ENTER)
	if guide != null:
		on_cobbles = str(guide.get("cur_surface")) == "sett"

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
		var free_rpm := IDLE_RPM + throttle * (REDLINE - 300.0 - IDLE_RPM)
		rpm = move_toward(rpm, free_rpm, (5000.0 if throttle > 0.0 else 2500.0) * delta)
	else:
		rpm = move_toward(rpm, 0.0, 3000.0 * delta)

	# ---- velocidade: motor, atrito (mais nos paralelepipedos), ar, travoes
	speed += accel * delta
	var resist := (0.16 if on_cobbles else 0.12) + 0.00045 * speed * speed
	var brake_dec := brake * 7.5 + (3.5 if handbrake else 0.0)
	speed = move_toward(speed, 0.0, (resist + brake_dec) * delta)
	tail_mat.emission_energy_multiplier = 4.0 if brake > 0.0 or handbrake else 0.6

	# ---- direcao com limite de aderencia (como um carro a serio)
	var steer_in := 0.0
	if left:
		steer_in += 1.0
	if right:
		steer_in -= 1.0
	var max_steer := deg_to_rad(33.0) * (1.0 - 0.8 * clampf(absf(speed) / 22.0, 0.0, 1.0))
	steer = move_toward(steer, steer_in * max_steer, (0.9 if steer_in != 0.0 else 1.4) * delta)
	var yaw_rate := speed / wheelbase * tan(steer)
	var grip := GRIP * (0.85 if on_cobbles else 1.0)
	var squeal := 0.0
	var lat := speed * yaw_rate
	if absf(lat) > grip:
		# Demasiado depressa para esta curva: o carro "foge de frente" e os pneus chiam.
		squeal = clampf((absf(lat) - grip) / grip * 2.0, 0.0, 1.0)
		yaw_rate = signf(yaw_rate) * grip / maxf(absf(speed), 0.1)
		lat = signf(lat) * grip
	if brake > 0.9 and absf(speed) > 9.0:
		squeal = maxf(squeal, 0.35)
	slip = lerpf(slip, squeal, clampf(8.0 * delta, 0.0, 1.0))
	lat_acc = lat
	rotation.y += yaw_rate * delta
	for fw in front_wheels:
		fw.rotation.y = steer
	for sp in spinners:
		sp.rotation.x = wrapf(sp.rotation.x - speed / CarMesh.WHEEL_R * delta, -PI, PI)
	wheel_spin.rotation.y = steer * 13.0

	# ---- mover e colisoes
	var forward := -global_transform.basis.z
	crash_cooldown = maxf(0.0, crash_cooldown - delta)
	var speed_before := absf(speed)
	velocity = forward * speed
	move_and_slide()
	if get_slide_collision_count() > 0 and speed_before > 4.0 and crash_cooldown <= 0.0:
		crashes += 1
		crash_cooldown = 1.0
		pitch_v -= speed_before * 0.04   # pancada
	var real_speed := get_real_velocity().dot(forward)
	if absf(real_speed) < absf(speed):
		speed = real_speed
	position.y = ground_y

	_suspension(delta)
	_check_rules(delta, up)

	var extra := 8.0 if driver_view else 16.0
	cam.fov = lerpf(cam.fov, 72.0 + extra * clampf(absf(speed) / 25.0, 0.0, 1.0), 4.0 * delta)


## Carrocaria a inclinar: mergulha ao travar, levanta ao acelerar, inclina nas curvas.
## Uma "mola com amortecedor" para cada eixo. Nos paralelepipedos, trepida.
func _suspension(delta: float) -> void:
	var long_acc := (speed - prev_speed) / maxf(delta, 0.001)
	prev_speed = speed
	var pitch_target := clampf(long_acc * 0.0055, -0.045, 0.035)
	var roll_target := clampf(-lat_acc * 0.0075, -0.06, 0.06)
	pitch_v += ((pitch_target - pitch) * 70.0 - pitch_v * 11.0) * delta
	pitch += pitch_v * delta
	roll_v += ((roll_target - roll) * 60.0 - roll_v * 10.0) * delta
	roll += roll_v * delta
	shake_t += delta
	var bump := 0.0
	var v := absf(speed)
	if on_cobbles and v > 0.5:
		bump = noise.randf_range(-1.0, 1.0) * 0.007 * clampf(v / 8.0, 0.0, 1.0)
	elif v > 2.0:
		bump = sin(shake_t * 31.0) * 0.0008 * clampf(v / 15.0, 0.0, 1.0)
	body.rotation = Vector3(pitch, 0.0, roll)
	body.position.y = bump


func _check_rules(delta: float, up: bool) -> void:
	belt_warn_t = maxf(0.0, belt_warn_t - delta)
	if not belt and absf(speed) > 2.0 and belt_warn_t <= 0.0:
		warn("Ponha o cinto de segurança! (K)", 0 if belt_penalized else 10)
		belt_penalized = true
		belt_warn_t = 15.0
	if handbrake and absf(speed) > 1.5 and not hb_penalized:
		warn("Está a andar com o travão de mão puxado! (Espaço)", 5)
		hb_penalized = true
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
		cam.rotation = Vector3(deg_to_rad(-4.0), look_yaw, 0.0)
	else:
		var want := global_transform * Vector3(0.0, 3.0, 7.5)
		cam.global_position = cam.global_position.lerp(want, clampf(4.0 * delta, 0.0, 1.0))
		cam.look_at(global_transform * Vector3(0.0, 1.2, -4.0), Vector3.UP)
		cam.rotate_object_local(Vector3.UP, look_yaw)

	# ---- ponteiros do tablier (de 135 a -135 graus)
	speed_needle.rotation.z = deg_to_rad(135.0 - 270.0 * clampf(absf(speed) * 3.6 / 200.0, 0.0, 1.0))
	rpm_needle.rotation.z = deg_to_rad(135.0 - 270.0 * clampf(rpm / 7000.0, 0.0, 1.0))

	# ---- espelho (atualiza dia sim, dia nao: poupa a placa grafica)
	var mirror_visible := mirror_on and driver_view and mirror_allowed
	mirror_frame.visible = mirror_visible
	mirror_frame_n += 1
	if mirror_visible:
		mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if mirror_frame_n % 2 == 0 else SubViewport.UPDATE_DISABLED
		mirror_frame.position = Vector2(vp.x / 2.0 - 164.0, 54.0)
		var local := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 1.5, 1.2))
		mirror_cam.global_transform = global_transform * local
	else:
		mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

	# ---- piscas (luz e "tic-tac")
	blink_t += delta
	var blink_on := blinker != 0 and fmod(blink_t, 0.7) < 0.35
	if blink_on != blink_was_on and blinker != 0:
		click_env = 1.0
	blink_was_on = blink_on
	blink_mat_l.emission_energy_multiplier = 3.0 if blink_on and blinker == -1 else 0.0
	blink_mat_r.emission_energy_multiplier = 3.0 if blink_on and blinker == 1 else 0.0

	# ---- painel no ecra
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

	warn_time = maxf(0.0, warn_time - delta)
	warn_label.visible = warn_time > 0.0
	warn_label.size = Vector2(vp.x, 80.0)
	warn_label.position = Vector2(0.0, 150.0)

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


## Som feito por codigo: motor (com harmonicos), pneus a chiar, vento, piso
## (paralelepipedos fazem barulho), piscas e buzina.
func _fill_audio() -> void:
	if playback == null:
		return
	var n := playback.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	var target_vol := 0.0
	if engine_on:
		target_vol = 0.10 + 0.20 * throttle
	var f_eng := maxf(rpm, 1.0) / 60.0 * 2.0 / MIX_RATE   # 4 cilindros: 2 explosoes por volta
	var v := absf(speed)
	var wind_amp := 0.12 * clampf(v / 30.0, 0.0, 1.0) * clampf(v / 30.0, 0.0, 1.0)
	var road_amp := (0.10 if on_cobbles else 0.025) * clampf(v / 12.0, 0.0, 1.0)
	var squeal_amp := 0.14 * slip
	var horn_amp := 0.14 if horn else 0.0
	var thr := throttle
	for i in range(n):
		snd_vol += (target_vol - snd_vol) * 0.002
		ph_engine = fmod(ph_engine + f_eng, 1.0)
		ph_sub = fmod(ph_sub + f_eng * 0.5, 1.0)
		var e := (ph_engine * 2.0 - 1.0) * 0.45 + sin(ph_sub * TAU) * 0.35 + sin(ph_engine * TAU * 2.0) * 0.15
		e += noise.randf_range(-0.2, 0.2) * thr
		lp_engine += (e - lp_engine) * 0.2
		var out := lp_engine * snd_vol
		# vento e rolamento (ruido filtrado)
		var rn := noise.randf_range(-1.0, 1.0)
		lp_wind += (rn - lp_wind) * 0.05
		lp_road += (rn - lp_road) * 0.015
		out += lp_wind * wind_amp + lp_road * road_amp * 4.0
		if squeal_amp > 0.001:
			ph_squeal = fmod(ph_squeal + (820.0 + sin(float(i) * 0.01) * 40.0) / MIX_RATE, 1.0)
			out += sin(ph_squeal * TAU) * squeal_amp
		if horn_amp > 0.0:
			ph_horn1 = fmod(ph_horn1 + 410.0 / MIX_RATE, 1.0)
			ph_horn2 = fmod(ph_horn2 + 512.0 / MIX_RATE, 1.0)
			out += (signf(ph_horn1 - 0.5) + signf(ph_horn2 - 0.5)) * 0.5 * horn_amp
		if click_env > 0.001:
			out += rn * click_env * 0.25
			click_env *= 0.993
		buf[i] = Vector2(out, out)
	playback.push_buffer(buf)
