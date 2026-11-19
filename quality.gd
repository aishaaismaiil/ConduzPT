extends Node
## Qualidade dos graficos, como nos jogos a serio.
## Tecla F: Auto -> Baixa -> Media -> Alta -> Auto.
## No modo Auto, baixa a qualidade se o jogo ficar lento (menos de 28 imagens por segundo)
## e sobe outra vez se houver folga.
##   Baixa: resolucao 3D a 55%, sem sombras, sem espelho, ve-se ate 380 m.
##   Media: resolucao 3D a 75%, sombras perto, espelho, ve-se ate 600 m.
##   Alta:  resolucao 3D a 100%, sombras, arestas suaves (MSAA), brilho, ve-se ate 950 m.
##   Ultra: so com o renderizador Forward+ (computador com placa grafica a serio):
##          luz indireta (SDFGI), sombras de contacto (SSAO), reflexos (SSR),
##          nevoeiro volumetrico, TAA, sombras ate 250 m, ve-se ate 1400 m.

const NAMES: Array[String] = ["Baixa", "Média", "Alta", "Ultra"]
const SCALE: Array[float] = [0.65, 0.8, 1.0, 1.0]   # menos de 0,65 fica tudo "aos quadradinhos"
const VIEW: Array[float] = [380.0, 600.0, 950.0, 1400.0]

var sun: DirectionalLight3D
var env: Environment
var car: Node
var level: int = 1
var auto: bool = true
var label: Label
var fps_avg: float = 60.0
var low_t: float = 0.0
var high_t: float = 0.0
var hold_t: float = 5.0
var max_level: int = 2
var forward_plus: bool = false


func setup(s: DirectionalLight3D, e: Environment, c: Node) -> void:
	sun = s
	env = e
	car = c
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	label = Label.new()
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	label.add_theme_constant_override("outline_size", 5)
	layer.add_child(label)
	var method := str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility"))
	forward_plus = method == "forward_plus"
	max_level = 3 if forward_plus else 2
	if forward_plus:
		level = 2
	print("Renderizador: ", method, " (nivel maximo: ", NAMES[max_level], ")")
	apply()


func apply() -> void:
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = SCALE[level]
	vp.msaa_3d = Viewport.MSAA_2X if level >= 2 else Viewport.MSAA_DISABLED
	var view: float = VIEW[level]
	if sun != null:
		sun.shadow_enabled = level >= 1
		sun.directional_shadow_max_distance = [0.0, 70.0, 140.0, 250.0][level]
		if level == 3:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	if env != null:
		env.fog_density = 2.3 / view
		env.glow_enabled = level >= 2
		# Efeitos que so existem no Forward+ (num computador com placa grafica a serio)
		if forward_plus:
			var ultra := level == 3
			env.ssao_enabled = ultra
			env.ssr_enabled = ultra
			env.sdfgi_enabled = ultra
			env.volumetric_fog_enabled = ultra
			env.volumetric_fog_density = 0.004
			vp.use_taa = ultra
	for n in get_tree().get_nodes_in_group("chunk"):
		(n as GeometryInstance3D).visibility_range_end = view * 0.75
	for n in get_tree().get_nodes_in_group("chunk_far"):
		(n as GeometryInstance3D).visibility_range_end = view
	var text_range: Array[float] = [35.0, 60.0, 90.0]
	for n in get_tree().get_nodes_in_group("sign_text"):
		(n as GeometryInstance3D).visibility_range_end = text_range[level]
	if car != null:
		car.set("mirror_allowed", true)   # os espelhos ficam sempre (sao importantes para conduzir)
		var cam: Camera3D = car.get("cam")
		if cam != null:
			cam.far = view + 150.0


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.physical_keycode != KEY_F:
		return
	if auto:
		auto = false
		level = 0
	elif level < max_level:
		level += 1
	else:
		auto = true
		level = 1
	hold_t = 5.0
	apply()


func _process(delta: float) -> void:
	fps_avg = lerpf(fps_avg, Engine.get_frames_per_second(), clampf(delta * 1.5, 0.0, 1.0))
	var vp := get_viewport().get_visible_rect().size
	label.text = "Gráficos: %s%s   %d FPS   (F para mudar)" % [NAMES[level], " (auto)" if auto else "", int(fps_avg)]
	label.position = Vector2(24.0, vp.y - 118.0)
	if not auto:
		return
	hold_t -= delta
	if hold_t > 0.0:
		return
	# O modo automatico nunca desce abaixo de "Media" (na "Baixa" o jogo fica feio demais);
	# a "Baixa" so se escolhe a mao com a tecla F.
	if (fps_avg < 22.0 and level > 1) or (fps_avg < 12.0 and level > 0):
		low_t += delta
	else:
		low_t = 0.0
	if fps_avg > 55.0 and level < max_level:
		high_t += delta
	else:
		high_t = 0.0
	if low_t > 3.0:
		level -= 1
		low_t = 0.0
		hold_t = 6.0
		apply()
	elif high_t > 10.0:
		level += 1
		high_t = 0.0
		hold_t = 25.0
		apply()
