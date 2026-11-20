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
##   V .................... mostrar tambem o painel no ecra (dentro do carro ve-se o tablier)

const CarMesh := preload("res://car_mesh.gd")

# ------------------------------------------------------------- motor e caixa
const IDLE_RPM: float = 850.0
const REDLINE: float = 6200.0
const STALL_RPM: float = 450.0
## Velocidade (m/s) a 1000 rpm em cada mudanca. Indice 0 = marcha-atras, 1..5.
const GEAR_SPEED: Array = [1.7, 1.7, 3.2, 4.9, 6.6, 8.4]   # 1.a: ate ~38 km/h, como num carro real
## Aceleracao maxima (m/s2) em cada mudanca, no pico do binario.
const GEAR_ACCEL: Array = [2.0, 2.4, 1.8, 1.3, 0.95, 0.7]
## Aderencia lateral maxima dos pneus (m/s2). Acima disto o carro "foge" de frente.
const GRIP: float = 7.2

@export var ground_y: float = 0.3
@export var manual: bool = true
@export var wheelbase: float = 2.8
## Pinta a carrocaria do teu carro real (pasta carros/meu_carro...) desta cor. Preto por defeito.
@export var paint_own_car: bool = true
@export var own_car_color: Color = Color(0.06, 0.06, 0.07)

var guide: Node                 # o instrutor (posto pelo city_loader): diz o piso da rua
var terrain = null              # alturas reais (terrain.gd); sem isso, o chao e plano
var slope: float = 0.0          # inclinacao da estrada (radianos; positivo = a subir)
var speed: float = 0.0          # m/s, positivo = para a frente
var crashes: int = 0
var faults_log: Array = []      # [{msg, pts, pos}] cada falta que tirou pontos
var penalty: int = 0            # pontos perdidos por infracoes (o instrutor le isto)
var fines_eur: int = 0          # total de multas (euros)
var stalls: int = 0
var crash_cooldown: float = 0.0
var damage: float = 0.0          # 0 a 100 %: com dano o motor perde forca; acima de 60 % deita fumo
var knock := Vector3.ZERO        # empurrao depois de uma batida (afasta os carros)
var crash_env: float = 0.0       # som da pancada
var shake: float = 0.0           # tremor da camara na batida
var smoke: CPUParticles3D
var driving: bool = true          # false quando estas a pe (tecla O): o carro ignora as teclas
var walker: Node3D
var sink: float = 0.0            # quanto o carro ja afundou na agua (m)
var in_water: bool = false
var splash: CPUParticles3D
var water_env: float = 0.0       # som da agua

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
const DRIVER_POS := Vector3(-0.36, 1.24, 0.5)
var cam: Camera3D
var driver_view: bool = true
var view_mode: int = 0           # tecla C: 0 = dentro do carro, 1 = fora (perto), 2 = fora (longe)
const CHASE := [Vector3(0.0, 3.0, 7.5), Vector3(0.0, 2.2, 5.2), Vector3(0.0, 5.0, 12.5)]
var look_yaw: float = 0.0
var shake_t: float = 0.0

# espelho retrovisor
var mirror_vp: SubViewport
var mirror_cam: Camera3D
var mirror_frame: ColorRect
var mirror_on: bool = true
var mirror_allowed: bool = true   # o gestor de qualidade desliga-o nos graficos "Baixa"
var mirror_frame_n: int = 0
var side_left_vp: SubViewport
var side_left_cam: Camera3D
var side_left_frame: ColorRect
var side_right_vp: SubViewport
var side_right_cam: Camera3D
var side_right_frame: ColorRect

# ------------------------------------------------------------- pecas visiveis
var body: Node3D                # carrocaria + interior + camara (inclina)
var body_mesh: MeshInstance3D   # carrocaria feita por codigo
var own_model: Node3D = null    # o carro real da jogadora (carros/meu_carro.glb), visto de fora
var wheel_pivots: Array[Node3D] = []
var tail_mat: StandardMaterial3D
var blink_mat_l: StandardMaterial3D
var blink_mat_r: StandardMaterial3D
var wheel_spin: Node3D          # volante
var cabin: Node3D               # interior feito por codigo (tablier, volante, alavanca...)
var own_interior := false       # o teu carro real tem interior (nome com "interior")
var cockpit_layer: CanvasLayer   # interior em imagem (texturas/interior_carro.png) por cima do ecra
var cockpit_rect: TextureRect
var cockpit_wheel: TextureRect   # volante em imagem (texturas/volante.png), roda com a direcao
const COCKPIT_IMG := Vector2(1600.0, 894.0)
const WHEEL_AT := Vector2(0.31, 0.86)   # centro do volante na imagem (fracao da largura/altura)
const WHEEL_SIZE := 0.36                # diametro do volante (fracao da largura da imagem)
var front_wheels: Array[Node3D] = []
var spinners: Array[Node3D] = []
var cluster_vp: SubViewport      # o quadrante do tablier e desenhado aqui (como um ecra)
var cluster_ui: Control
var shifter: Node3D              # alavanca das mudancas (mexe-se em H)
var shifter_x: float = 0.0
var shifter_z: float = 0.0
var hud_on_screen: bool = false  # tecla V: mostrar tambem o painel no ecra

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
var lp_crash: float = 0.0
var lp_water: float = 0.0
var ph_horn2: float = 0.0
var lp_engine: float = 0.0
var lp_wind: float = 0.0
var lp_road: float = 0.0
var click_env: float = 0.0
var snd_vol: float = 0.0
var noise := RandomNumberGenerator.new()
var sound_on: bool = true


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	noise.randomize()
	_build_collision()
	_build_body()
	_build_interior()
	_load_own_model()
	_build_contact_shadow()
	_build_camera()
	_build_mirror()
	_build_cockpit()
	_build_hud()
	_build_sound()


func place_at(pos: Vector3, yaw: float) -> void:
	position = pos
	rotation.y = yaw
	speed = 0.0
	prev_speed = 0.0
	steer = 0.0
	velocity = Vector3.ZERO
	repair()


## Mostra um aviso no ecra e (se pts > 0) tira pontos.
func warn(msg: String, pts: int) -> void:
	penalty += pts
	if pts > 0:
		# registo das faltas (para o relatorio do exame e as estrelas das aulas)
		faults_log.append({"msg": msg.split("\n")[0], "pts": pts, "pos": Vector2(position.x, position.z)})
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
	body_mesh = mi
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
			wheel_pivots.append(pivot)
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
	cabin = Node3D.new()
	body.add_child(cabin)
	_box(Vector3(1.6, 0.14, 0.5), Vector3(0.0, 0.91, -0.33), dash, cabin)         # tablier
	_box(Vector3(0.36, 0.09, 0.16), Vector3(DRIVER_POS.x, 1.04, -0.3), dash, cabin)  # pala do painel
	_box(Vector3(1.4, 0.03, 1.0), Vector3(0.0, 1.39, 0.45), liner, cabin)          # forro do tejadilho
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.04, 0.42, 1.9), Vector3(0.83 * sx, 0.72, 0.45), grey, cabin)  # portas
		# pilares da frente, inclinados como o para-brisas
		var p := _box(Vector3(0.07, 0.8, 0.07), Vector3(0.76 * sx, 1.16, -0.39), dash, cabin)
		p.rotation.x = deg_to_rad(50.0)
	_box(Vector3(0.24, 0.07, 0.03), Vector3(0.0, 1.33, -0.05), dash, cabin)       # espelho interior
	_box(Vector3(0.3, 0.06, 0.6), Vector3(0.0, 0.7, 0.2), grey, cabin)            # consola
	# Volante
	var pivot := Node3D.new()
	pivot.position = Vector3(DRIVER_POS.x, 0.98, -0.1)
	pivot.rotation_degrees = Vector3(62.0, 0.0, 0.0)
	cabin.add_child(pivot)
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
	# Quadrante de instrumentos (desenhado em 2D e posto no tablier, atras do volante)
	_build_cluster()
	# Alavanca das mudancas (saida da consola central, inclinada para a condutora)
	var base := _box(Vector3(0.14, 0.14, 0.03), Vector3(-0.08, 0.86, -0.075), grey, cabin)
	base.rotation.x = deg_to_rad(-20.0)
	shifter = Node3D.new()
	shifter.position = Vector3(-0.08, 0.86, -0.06)
	cabin.add_child(shifter)
	_box(Vector3(0.022, 0.16, 0.022), Vector3(0.0, 0.08, 0.0), CarMesh.mat(Color(0.5, 0.5, 0.52), 0.8, 0.3), shifter)
	var knob := MeshInstance3D.new()
	var ks := SphereMesh.new()
	ks.radius = 0.032
	ks.height = 0.064
	knob.mesh = ks
	knob.position = Vector3(0.0, 0.17, 0.0)
	knob.material_override = CarMesh.mat(Color(0.05, 0.05, 0.05), 0.0, 0.4)
	shifter.add_child(knob)


func _build_cluster() -> void:
	cluster_vp = SubViewport.new()
	cluster_vp.size = Vector2i(640, 240)
	cluster_vp.transparent_bg = false
	cluster_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(cluster_vp)
	cluster_ui = Control.new()
	cluster_ui.size = Vector2(640.0, 240.0)
	cluster_vp.add_child(cluster_ui)
	cluster_ui.draw.connect(_draw_cluster)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.40, 0.15)
	quad.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = cluster_vp.get_texture()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material_override = m
	# virado para a condutora (a QuadMesh olha para +Z, que e para tras do carro)
	quad.position = Vector3(DRIVER_POS.x, 1.0, -0.36)
	quad.rotation.x = deg_to_rad(-15.0)
	cabin.add_child(quad)


## Desenha o quadrante: velocimetro (esquerda), conta-rotacoes (direita), mudanca,
## luzes de aviso e piscas. Como num carro a serio.
func _draw_cluster() -> void:
	var ui := cluster_ui
	var font := ThemeDB.fallback_font
	ui.draw_rect(Rect2(0.0, 0.0, 640.0, 240.0), Color(0.02, 0.02, 0.025))
	_gauge(ui, font, Vector2(150.0, 125.0), 105.0, absf(speed) * 3.6, 220.0, 20.0, "km/h", 999.0)
	_gauge(ui, font, Vector2(490.0, 125.0), 105.0, rpm / 1000.0, 8.0, 1.0, "x1000 rpm", 6.0)
	# mudanca e caixa
	var gtxt := "N"
	if gear == -1:
		gtxt = "R"
	elif gear >= 1:
		gtxt = ("D" + str(auto_gear)) if not manual else str(gear)
	ui.draw_string(font, Vector2(290.0, 135.0), gtxt, HORIZONTAL_ALIGNMENT_CENTER, 60.0, 56, Color(1.0, 1.0, 1.0))
	ui.draw_string(font, Vector2(270.0, 170.0), "%d km/h" % int(absf(speed) * 3.6), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 20, Color(0.7, 0.85, 1.0))
	# luzes de aviso
	var blink_on := blinker != 0 and fmod(blink_t, 0.7) < 0.35
	var off := Color(0.12, 0.12, 0.13)
	_arrow(ui, Vector2(285.0, 40.0), -1.0, Color(0.2, 1.0, 0.3) if blink_on and blinker == -1 else off)
	_arrow(ui, Vector2(355.0, 40.0), 1.0, Color(0.2, 1.0, 0.3) if blink_on and blinker == 1 else off)
	ui.draw_string(font, Vector2(268.0, 215.0), "(P)", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, Color(1.0, 0.15, 0.1) if handbrake else off)
	ui.draw_string(font, Vector2(318.0, 215.0), "CINTO", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, off if belt else Color(1.0, 0.15, 0.1))
	ui.draw_string(font, Vector2(296.0, 236.0), "MOTOR", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, off if engine_on else Color(1.0, 0.6, 0.0))


func _gauge(ui: Control, font: Font, c: Vector2, r: float, value: float, vmax: float, step: float, unit: String, red_from: float) -> void:
	var a0 := deg_to_rad(135.0)    # 0 em baixo a esquerda
	var a1 := deg_to_rad(405.0)    # maximo em baixo a direita
	ui.draw_arc(c, r, a0, a1, 48, Color(0.35, 0.35, 0.38), 3.0)
	if red_from < vmax:
		ui.draw_arc(c, r - 4.0, a0 + (a1 - a0) * red_from / vmax, a1, 16, Color(0.9, 0.1, 0.1), 7.0)
	var v := 0.0
	while v <= vmax + 0.01:
		var a := a0 + (a1 - a0) * v / vmax
		var dir := Vector2(cos(a), sin(a))
		ui.draw_line(c + dir * (r - 14.0), c + dir * r, Color(0.9, 0.9, 0.9), 2.0)
		ui.draw_string(font, c + dir * (r - 32.0) + Vector2(-14.0, 6.0), str(int(v)), HORIZONTAL_ALIGNMENT_CENTER, 28.0, 14, Color(0.85, 0.85, 0.85))
		v += step
	var av := a0 + (a1 - a0) * clampf(value / vmax, 0.0, 1.0)
	var nd := Vector2(cos(av), sin(av))
	ui.draw_line(c - nd * 12.0, c + nd * (r - 8.0), Color(1.0, 0.35, 0.05), 4.0)
	ui.draw_circle(c, 9.0, Color(0.15, 0.15, 0.16))
	ui.draw_string(font, c + Vector2(-40.0, 50.0), unit, HORIZONTAL_ALIGNMENT_CENTER, 80.0, 14, Color(0.6, 0.6, 0.65))


func _arrow(ui: Control, c: Vector2, dir: float, col: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(18.0 * dir, 0.0), c + Vector2(0.0, -14.0), c + Vector2(0.0, -6.0),
		c + Vector2(-16.0 * dir, -6.0), c + Vector2(-16.0 * dir, 6.0), c + Vector2(0.0, 6.0), c + Vector2(0.0, 14.0)])
	ui.draw_colored_polygon(pts, col)


## A carrocaria e a parte do modelo com mais triangulos (tirando vidros e transparencias):
## escurece-se essa cor (com textura, multiplica; sem textura, troca) e fica com verniz brilhante.
func _paint_body(mesh: ArrayMesh, col: Color) -> void:
	var best := -1
	var best_n := 0
	for si in range(mesh.get_surface_count()):
		var m := mesh.surface_get_material(si) as StandardMaterial3D
		if m == null or m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or m.albedo_color.a < 0.9:
			continue
		var n := mesh.surface_get_array_len(si)
		if n > best_n:
			best_n = n
			best = si
	if best == -1:
		return
	var src := mesh.surface_get_material(best) as StandardMaterial3D
	var m2 := src.duplicate() as StandardMaterial3D
	if m2.albedo_texture != null:
		m2.albedo_color = Color(col.r * 2.2, col.g * 2.2, col.b * 2.2)
	else:
		m2.albedo_color = col
	m2.metallic = 0.55
	m2.roughness = 0.22
	mesh.surface_set_material(best, m2)
	print("O teu carro: carrocaria pintada (", m2.resource_name if m2.resource_name != "" else "parte " + str(best), ")")


## Sombra escura e suave mesmo por baixo do carro: "cola" o carro ao chao (nos jogos chama-se
## sombra de contacto). Sem ela o carro parece flutuar, sobretudo na camara de fora.
func _build_contact_shadow() -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var dx := (float(x) - 31.5) / 31.5
			var dy := (float(y) - 31.5) / 31.5
			var d := sqrt(dx * dx * 1.0 + dy * dy * 1.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.0, 0.0, 0.0, minf(a * 1.6, 1.0) * 0.85))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.3, 5.0)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, 0.03, 0.0)
	add_child(mi)


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.far = 1500.0
	cam.fov = 72.0
	body.add_child(cam)
	_apply_view()
	cam.make_current()


## O teu carro real: carros/meu_carro.glb (ou .gltf/.fbx). Aparece na camara de fora;
## dentro do carro continua o tablier com ponteiros, volante e alavanca.
func _load_own_model() -> void:
	var dir := DirAccess.open("res://carros")
	if dir == null:
		return
	for f in dir.get_files():
		var low := f.to_lower()
		if not low.begins_with("meu_carro"):
			continue
		if not (low.ends_with(".glb") or low.ends_with(".gltf") or low.ends_with(".fbx")):
			continue
		var mesh: ArrayMesh = CarMesh.flatten_cached("res://carros/" + f, 4.4, false, low.contains("inverter"), 400000)
		if mesh == null:
			continue
		if paint_own_car:
			_paint_body(mesh, own_car_color)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position.y = -0.1   # as rodas "pousadas" no asfalto (o pneu achata)
		body.add_child(mi)
		own_model = mi
		own_interior = low.contains("interior")
		print("O teu carro: res://carros/", f, "  (interior do modelo: ", own_interior, ")")
		return


func _model_box(n: Node3D) -> AABB:
	var inv := body.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = c
		var b := inv * mi.global_transform * mi.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box


func _apply_view() -> void:
	look_yaw = 0.0
	# Com o carro real: de fora ve-se o modelo; de dentro, o habitaculo feito por codigo.
	if own_model != null:
		# meu_carro_interior.glb: o modelo tem bancos/tablier/volante -> ve-se tambem por dentro
		var inside_model := own_interior and driver_view
		own_model.visible = (not driver_view) or inside_model
		body_mesh.visible = driver_view and not inside_model
		if cabin != null:
			cabin.visible = not inside_model
		for wp in wheel_pivots:
			wp.visible = driver_view and not inside_model
	if driver_view:
		cam.top_level = false
		cam.near = 0.1
		cam.position = DRIVER_POS
		cam.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	else:
		cam.near = 0.3
		cam.top_level = true
		cam.global_position = global_transform * (CHASE[view_mode] as Vector3)


## Interior fotografico (imagens geradas no Gemini, verde recortado por tools/imagens_gemini.py):
## so na camara de dentro; quando olhas para os lados (Q/E/B) desaparece e ve-se o interior 3D.
func _build_cockpit() -> void:
	if own_interior:
		return
	if not (ResourceLoader.exists("res://texturas/interior_carro.png") and ResourceLoader.exists("res://texturas/volante.png")):
		return
	cockpit_layer = CanvasLayer.new()
	cockpit_layer.layer = 1   # por baixo dos espelhos (2) e do HUD (3)
	add_child(cockpit_layer)
	cockpit_rect = TextureRect.new()
	cockpit_rect.texture = load("res://texturas/interior_carro.png") as Texture2D
	cockpit_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cockpit_rect.stretch_mode = TextureRect.STRETCH_SCALE
	cockpit_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cockpit_layer.add_child(cockpit_rect)
	cockpit_wheel = TextureRect.new()
	cockpit_wheel.texture = load("res://texturas/volante.png") as Texture2D
	cockpit_wheel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cockpit_wheel.stretch_mode = TextureRect.STRETCH_SCALE
	cockpit_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cockpit_layer.add_child(cockpit_wheel)
	print("Interior: imagem (texturas/interior_carro.png + volante.png)")


## Ajusta o interior em imagem ao tamanho do ecra (cobre tudo, sem deformar) e roda o volante.
func _update_cockpit(vp: Vector2) -> void:
	if cockpit_layer == null:
		return
	var fade := 1.0 - smoothstep(0.22, 0.45, absf(look_yaw))
	var on := driver_view and driving and fade > 0.02
	cockpit_layer.visible = on
	if cabin != null:
		cabin.visible = not on
	if not on:
		return
	var k := maxf(vp.x / COCKPIT_IMG.x, vp.y / COCKPIT_IMG.y)
	var sz := COCKPIT_IMG * k
	var off := (vp - sz) / 2.0
	cockpit_rect.position = off
	cockpit_rect.size = sz
	cockpit_rect.modulate.a = fade
	var d := sz.x * WHEEL_SIZE
	cockpit_wheel.size = Vector2(d, d)
	cockpit_wheel.pivot_offset = Vector2(d, d) / 2.0
	cockpit_wheel.position = off + Vector2(sz.x * WHEEL_AT.x, sz.y * WHEEL_AT.y) - Vector2(d, d) / 2.0
	cockpit_wheel.rotation = -steer * 13.0
	cockpit_wheel.modulate.a = fade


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
	var l := _side_mirror(layer)
	side_left_vp = l[0]
	side_left_cam = l[1]
	side_left_frame = l[2]
	var r := _side_mirror(layer)
	side_right_vp = r[0]
	side_right_cam = r[1]
	side_right_frame = r[2]


## Espelho lateral: imagem pequena (poupa a placa grafica), com moldura escura arredondada.
func _side_mirror(layer: CanvasLayer) -> Array:
	var svp := SubViewport.new()
	svp.size = Vector2i(200, 130)
	svp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	layer.add_child(svp)
	var scam := Camera3D.new()
	scam.fov = 38.0
	scam.near = 0.3
	scam.far = 200.0
	svp.add_child(scam)
	scam.make_current()
	var frame := ColorRect.new()
	frame.color = Color(0.04, 0.04, 0.05)
	frame.size = Vector2(220.0, 148.0)
	layer.add_child(frame)
	var img := TextureRect.new()
	img.texture = svp.get_texture()
	img.flip_h = true
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_SCALE
	img.position = Vector2(8.0, 8.0)
	img.size = Vector2(204.0, 132.0)
	frame.add_child(img)
	return [svp, scam, frame]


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
	warn_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # dicas compridas partem-se em linhas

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
		+ "C: vista (dentro / fora perto / fora longe)   M: espelho   O: sair a pé\n" \
		+ "V: mostrar também o painel no ecrã    U: som ligado / desligado\n" \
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
	audio.volume_db = -10.0
	add_child(audio)
	audio.play()
	playback = audio.get_stream_playback() as AudioStreamGeneratorPlayback


# =============================================================== teclas

func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.physical_keycode == KEY_O:
		_toggle_on_foot()
		return
	if not driving:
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
			view_mode = (view_mode + 1) % 3
			driver_view = view_mode == 0
			_apply_view()
			warn_label.text = ["Vista: dentro do carro", "Vista: fora do carro (perto)", "Vista: fora do carro (longe)"][view_mode] + "   (C muda)"
			warn_time = 1.8
		KEY_M:
			mirror_on = not mirror_on
		KEY_H:
			help_panel.visible = not help_panel.visible
		KEY_V:
			hud_on_screen = not hud_on_screen
		KEY_U:
			sound_on = not sound_on
			warn("Som " + ("ligado." if sound_on else "desligado."), 0)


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
	var up := driving and (Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))
	var down := driving and (Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
	var left := driving and (Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	var right := driving and (Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))
	clutch = driving and manual and Input.is_physical_key_pressed(KEY_SHIFT)
	horn = driving and Input.is_physical_key_pressed(KEY_ENTER)
	if guide != null:
		on_cobbles = str(guide.get("cur_surface")) == "sett"

	# Pedais: o acelerador e o travao entram aos poucos (teclado = tudo ou nada).
	throttle = move_toward(throttle, 1.0 if up else 0.0, (1.4 if up else 4.0) * delta)
	if down:
		brake = move_toward(maxf(brake, 0.3), 1.0, 1.6 * delta)
	else:
		brake = 0.0
	if not driving:
		brake = 1.0   # a pe: o carro fica travado
		throttle = 0.0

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
		var max_acc: float = GEAR_ACCEL[idx] * (1.0 - damage / 180.0)   # carro batido anda menos
		var wheel_rpm := speed * dir_sign / ratio * 1000.0
		var low_gear := g_eff == 1 or g_eff == -1 or not manual
		if manual and wheel_rpm < -120.0:
			_stall("O carro descaiu para trás (numa subida, use o travão de mão para arrancar).")
		elif manual and not low_gear and wheel_rpm < STALL_RPM:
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

	# ---- velocidade: motor, gravidade nas subidas/descidas, atrito, ar, travoes
	speed += accel * delta
	speed -= 9.81 * sin(slope) * delta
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
	# Direcao mais suave: o volante roda devagar, volta sozinho ao centro e,
	# a andar depressa, vira bem menos (para nao ir parar a outro sitio).
	var max_steer := deg_to_rad(32.0) * (1.0 - 0.88 * clampf(absf(speed) / 20.0, 0.0, 1.0))
	var rate := 0.55 if steer_in != 0.0 else 1.6
	if steer_in != 0.0 and signf(steer_in) != signf(steer) and absf(steer) > 0.01:
		rate = 1.2   # a corrigir para o outro lado: mais rapido
	steer = move_toward(steer, steer_in * max_steer, rate * delta)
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
	knock = knock.move_toward(Vector3.ZERO, 9.0 * delta)
	shake = maxf(0.0, shake - delta * 1.5)
	velocity = forward * speed + knock
	move_and_slide()
	var hit_now := false
	if get_slide_collision_count() > 0 and speed_before > 2.5 and crash_cooldown <= 0.0:
		_crash(get_slide_collision(0), speed_before)
		hit_now = true
	var real_speed := get_real_velocity().dot(forward)
	if not hit_now and absf(real_speed) < absf(speed):
		speed = real_speed
	_follow_ground()
	_check_water(delta)

	_suspension(delta)
	_check_rules(delta, up)

	# Campo de visao parecido com o dos olhos (dentro do carro) e mais largo na camara de fora
	var base_fov := 70.0 if driver_view else 72.0
	var extra := 5.0 if driver_view else 14.0
	cam.fov = lerpf(cam.fov, base_fov + extra * clampf(absf(speed) / 25.0, 0.0, 1.0), 4.0 * delta)
	# tremor da camara numa batida
	cam.h_offset = (randf() - 0.5) * shake * 0.12
	cam.v_offset = (randf() - 0.5) * shake * 0.12


## Batida (como no GTA): os carros afastam-se, o teu fica com dano, ouve-se a pancada
## e o carro em que bateste fica parado uns segundos (e empurrado).
func _crash(col: KinematicCollision3D, impact: float) -> void:
	crashes += 1
	crash_cooldown = 0.6
	var n := col.get_normal()
	n.y = 0.0
	if n.length() < 0.01:
		n = global_transform.basis.z
	n = n.normalized()
	# ricochete: perde quase toda a velocidade e e empurrado para tras
	speed = -signf(speed) * impact * 0.18
	knock = n * impact * 0.45
	damage = minf(100.0, damage + impact * 2.2)
	crash_env = clampf(impact / 14.0, 0.25, 1.0)
	shake = clampf(impact / 18.0, 0.15, 0.8)
	pitch_v -= impact * 0.05
	roll_v += (randf() - 0.5) * impact * 0.04
	var other = col.get_collider()
	if other != null and guide != null:
		var tr = guide.get("traffic")
		if tr != null and tr.has_method("hit"):
			tr.call("hit", other, -n, impact)
	if impact > 6.0:
		warn("Batida! Dano do carro: %d %%" % int(damage), 0)
	if damage >= 60.0:
		_start_smoke()
	if damage >= 100.0 and engine_on:
		engine_on = false
		warn("O carro ficou desfeito e o motor parou. (T repoe o carro)", 0)


func _start_smoke() -> void:
	if smoke != null:
		smoke.amount = int(clampf(damage / 2.0, 20.0, 50.0))
		return
	smoke = CPUParticles3D.new()
	smoke.amount = 30
	smoke.lifetime = 2.2
	smoke.local_coords = false
	smoke.direction = Vector3.UP
	smoke.spread = 25.0
	smoke.initial_velocity_min = 0.6
	smoke.initial_velocity_max = 1.4
	smoke.gravity = Vector3(0.0, 0.6, 0.0)
	smoke.scale_amount_min = 0.6
	smoke.scale_amount_max = 1.6
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.35, 0.35, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	smoke.mesh = q
	smoke.position = Vector3(0.0, 0.9, -1.6)   # capo
	add_child(smoke)


## Tecla O: sair do carro e andar a pe (ou voltar a entrar, se estiveres perto da porta).
func _toggle_on_foot() -> void:
	if driving:
		if absf(speed) > 1.0:
			warn("Pare o carro antes de sair.", 0)
			return
		driving = false
		handbrake = true
		walker = CharacterBody3D.new()
		walker.set_script(load("res://a_pe.gd"))
		get_parent().add_child(walker)
		var side := global_transform.basis.x
		walker.call("start", self, global_position - side * 1.6)
		warn("Estás a pé. W/S andar, A/D virar, rato para olhar, Shift correr. O perto do carro para entrar.", 0)
	else:
		if walker == null:
			return
		if walker.global_position.distance_to(global_position) > 4.0:
			warn("Aproxima-te do carro (menos de 4 m) para entrar.", 0)
			return
		walker.queue_free()
		walker = null
		driving = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		cam.make_current()
		warn("De volta ao carro.", 0)


## Caiu ao rio? Salpicos, som de agua, o carro trava e vai afundando; o motor morre.
func _check_water(delta: float) -> void:
	var loader := get_parent()
	if loader == null or not loader.has_method("in_water"):
		return
	var wet: bool = loader.call("in_water", Vector2(position.x, position.z))
	if wet and not in_water:
		in_water = true
		_splash(clampf(absf(speed) / 8.0, 0.4, 1.5))
		water_env = 1.0
		warn("Caiu ao rio! O carro esta a afundar. (T para repor o carro)", 0)
	if not wet and in_water:
		in_water = false
	if in_water:
		speed = move_toward(speed, 0.0, 9.0 * delta)
		sink = minf(sink + delta * 0.35, 1.6)
		if engine_on and sink > 0.4:
			engine_on = false
	else:
		sink = maxf(sink - delta * 2.0, 0.0)
	# a agua esta a 0,22 m; o carro desce ate ficar meio dentro dela
	if sink > 0.0:
		position.y = minf(position.y, 0.22 + ground_y) - sink


func _splash(power: float) -> void:
	if splash == null:
		splash = CPUParticles3D.new()
		splash.one_shot = true
		splash.explosiveness = 0.9
		splash.lifetime = 1.4
		splash.local_coords = false
		splash.direction = Vector3.UP
		splash.spread = 60.0
		splash.gravity = Vector3(0.0, -9.8, 0.0)
		splash.scale_amount_min = 0.3
		splash.scale_amount_max = 0.9
		var q := QuadMesh.new()
		q.size = Vector2(0.5, 0.5)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.85, 0.92, 1.0, 0.7)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		q.material = m
		splash.mesh = q
		add_child(splash)
	splash.amount = int(60.0 * power)
	splash.initial_velocity_min = 2.0 * power
	splash.initial_velocity_max = 6.0 * power
	splash.restart()
	splash.emitting = true


## Repor o carro (tecla T) tambem o arranja.
func repair() -> void:
	damage = 0.0
	sink = 0.0
	in_water = false
	knock = Vector3.ZERO
	if smoke != null:
		smoke.queue_free()
		smoke = null


## Segue o relevo: altura do chao e inclinacao (frente/tras e lados) a partir das alturas reais.
func _follow_ground() -> void:
	if terrain == null or not bool(terrain.get("ok")):
		position.y = ground_y
		slope = 0.0
		return
	var yaw := rotation.y
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var rgt := Vector2(-fwd.y, fwd.x)
	var p := Vector2(position.x, position.z)
	var hf: float = terrain.h2(p + fwd * 1.4)
	var hb: float = terrain.h2(p - fwd * 1.4)
	var hr: float = terrain.h2(p + rgt * 0.8)
	var hl: float = terrain.h2(p - rgt * 0.8)
	slope = atan2(hf - hb, 2.8)
	var side := atan2(hr - hl, 1.6)
	position.y = (hf + hb) / 2.0 + ground_y
	rotation.x = slope
	rotation.z = side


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
		var want := global_transform * (CHASE[view_mode] as Vector3)
		cam.global_position = cam.global_position.lerp(want, clampf(4.0 * delta, 0.0, 1.0))
		cam.look_at(global_transform * Vector3(0.0, 1.2, -4.0), Vector3.UP)
		cam.rotate_object_local(Vector3.UP, look_yaw)

	# ---- quadrante do tablier e alavanca das mudancas (posicoes em H)
	cluster_ui.queue_redraw()
	var gx := 0.0
	var gz := 0.0
	if manual:
		match gear:
			1:
				gx = -1.0
				gz = -1.0
			2:
				gx = -1.0
				gz = 1.0
			3:
				gz = -1.0
			4:
				gz = 1.0
			5:
				gx = 1.0
				gz = -1.0
			-1:
				gx = 1.0
				gz = 1.0
	else:
		gz = 1.0 if gear == 1 else (-1.0 if gear == -1 else 0.0)
	shifter_x = lerpf(shifter_x, gx, clampf(12.0 * delta, 0.0, 1.0))
	shifter_z = lerpf(shifter_z, gz, clampf(12.0 * delta, 0.0, 1.0))
	shifter.rotation = Vector3(deg_to_rad(35.0 + 16.0 * shifter_z), 0.0, deg_to_rad(-14.0 * shifter_x))

	# ---- espelhos: retrovisor + laterais. So um e atualizado em cada imagem (a vez),
	# para poupar a placa grafica.
	var mirror_visible := mirror_on and driver_view and mirror_allowed
	mirror_frame.visible = mirror_visible
	side_left_frame.visible = mirror_visible
	side_right_frame.visible = mirror_visible
	mirror_frame_n += 1
	var turn := mirror_frame_n % 3
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if mirror_visible and turn == 0 else SubViewport.UPDATE_DISABLED
	side_left_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if mirror_visible and turn == 1 else SubViewport.UPDATE_DISABLED
	side_right_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if mirror_visible and turn == 2 else SubViewport.UPDATE_DISABLED
	if mirror_visible:
		mirror_frame.position = Vector2(vp.x / 2.0 - 164.0, 54.0)
		var local := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 1.5, 1.2))
		mirror_cam.global_transform = global_transform * local
		# laterais: no sitio dos espelhos do carro, a olhar para tras e um pouco para fora
		side_left_frame.position = Vector2(16.0, vp.y * 0.5 - 40.0)
		side_right_frame.position = Vector2(vp.x - 236.0, vp.y * 0.5 - 40.0)
		side_left_cam.global_transform = global_transform * Transform3D(Basis(Vector3.UP, PI - deg_to_rad(12.0)), Vector3(-1.0, 1.05, -0.5))
		side_right_cam.global_transform = global_transform * Transform3D(Basis(Vector3.UP, PI + deg_to_rad(12.0)), Vector3(1.0, 1.05, -0.5))

	# ---- piscas (luz e "tic-tac")
	blink_t += delta
	var blink_on := blinker != 0 and fmod(blink_t, 0.7) < 0.35
	if blink_on != blink_was_on and blinker != 0:
		click_env = 1.0
	blink_was_on = blink_on
	blink_mat_l.emission_energy_multiplier = 3.0 if blink_on and blinker == -1 else 0.0
	blink_mat_r.emission_energy_multiplier = 3.0 if blink_on and blinker == 1 else 0.0

	# ---- painel no ecra (so fora do carro ou com a tecla V: dentro, ve-se o tablier)
	_update_cockpit(vp)
	# com o interior em imagem o tablier 3D esconde-se: o painel (velocidade, mudanca) aparece no ecra
	var cockpit_on := cockpit_layer != null and cockpit_layer.visible
	dash_bg.visible = hud_on_screen or not driver_view or cockpit_on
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
	warn_label.size = Vector2(vp.x * 0.8, 0.0)
	warn_label.position = Vector2(vp.x * 0.1, 150.0)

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


## Som feito por codigo, suave como num carro normal visto de dentro:
## o motor e um "ronronar" grave (so sobe de volume com rotacoes altas ou acelerador a fundo),
## mais um pouco de vento e de estrada. Pneus a chiar, piscas e buzina por cima.
## Tecla U: ligar / desligar o som.
func _fill_audio() -> void:
	if playback == null:
		return
	var n := playback.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	var target_vol := 0.0
	if engine_on and sound_on:
		var rev := clampf((rpm - IDLE_RPM) / (REDLINE - IDLE_RPM), 0.0, 1.0)
		var eng_load := throttle * (0.6 if clutch or gear == 0 else 1.0)
		target_vol = 0.035 + 0.05 * eng_load + 0.07 * rev * rev
	var f_eng := maxf(rpm, 1.0) / 60.0 * 2.0 / MIX_RATE   # 4 cilindros: 2 explosoes por volta
	var v := absf(speed)
	var on := 1.0 if sound_on else 0.0
	var wind_amp := 0.05 * on * clampf(v / 30.0, 0.0, 1.0) * clampf(v / 30.0, 0.0, 1.0)
	var road_amp := (0.035 if on_cobbles else 0.01) * on * clampf(v / 12.0, 0.0, 1.0)
	var squeal_amp := 0.07 * slip * on
	var horn_amp := 0.1 * on if horn else 0.0
	var rough := 0.04 + 0.12 * throttle
	for i in range(n):
		snd_vol += (target_vol - snd_vol) * 0.0015
		ph_engine = fmod(ph_engine + f_eng, 1.0)
		ph_sub = fmod(ph_sub + f_eng * 0.5, 1.0)
		# grave e redondo: fundamental + meia frequencia + um pouco do dobro (sem "serrote")
		var e := sin(ph_engine * TAU) * 0.55 + sin(ph_sub * TAU) * 0.35 + sin(ph_engine * TAU * 2.0) * 0.1
		var rn := noise.randf_range(-1.0, 1.0)
		e *= 1.0 + rn * rough * 0.5
		lp_engine += (e - lp_engine) * 0.08
		var out := lp_engine * snd_vol
		lp_wind += (rn - lp_wind) * 0.03
		lp_road += (rn - lp_road) * 0.01
		out += lp_wind * wind_amp + lp_road * road_amp * 4.0
		if squeal_amp > 0.001:
			ph_squeal = fmod(ph_squeal + (820.0 + sin(float(i) * 0.01) * 40.0) / MIX_RATE, 1.0)
			out += sin(ph_squeal * TAU) * squeal_amp
		if horn_amp > 0.0:
			ph_horn1 = fmod(ph_horn1 + 410.0 / MIX_RATE, 1.0)
			ph_horn2 = fmod(ph_horn2 + 512.0 / MIX_RATE, 1.0)
			out += (sin(ph_horn1 * TAU) + sin(ph_horn2 * TAU)) * 0.5 * horn_amp
		if water_env > 0.001:
			lp_water += (rn - lp_water) * 0.2
			out += lp_water * water_env * 0.6 * on
			water_env *= 0.99993
		if crash_env > 0.001:
			lp_crash += (rn - lp_crash) * 0.05
			out += (lp_crash * 2.5 + rn * 0.15) * crash_env * on
			crash_env *= 0.9997
		if click_env > 0.001:
			out += rn * click_env * 0.12 * on
			click_env *= 0.99
		buf[i] = Vector2(out, out)
	playback.push_buffer(buf)
