extends Node
## Qualidade dos graficos, como nos jogos a serio.
## Tecla F: Auto -> Baixa -> Media -> Alta -> Auto.
## No modo Auto, baixa a qualidade se o jogo ficar lento (menos de 28 imagens por segundo)
## e sobe outra vez se houver folga.
##   Baixa: resolucao 3D a 55%, sem sombras, sem espelho, ve-se ate 380 m.
##   Media: resolucao 3D a 75%, sombras perto, espelho, ve-se ate 600 m.
##   Alta:  resolucao 3D a 100%, sombras, arestas suaves (MSAA), brilho, ve-se ate 950 m.

const NAMES: Array[String] = ["Baixa", "Média", "Alta"]
const SCALE: Array[float] = [0.55, 0.75, 1.0]
const VIEW: Array[float] = [380.0, 600.0, 950.0]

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
	apply()


func apply() -> void:
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = SCALE[level]
	vp.msaa_3d = Viewport.MSAA_2X if level == 2 else Viewport.MSAA_DISABLED
	var view: float = VIEW[level]
	if sun != null:
		sun.shadow_enabled = level >= 1
		sun.directional_shadow_max_distance = 70.0 if level == 1 else 140.0
	if env != null:
		env.fog_density = 2.3 / view
		env.glow_enabled = level == 2
	for n in get_tree().get_nodes_in_group("chunk"):
		(n as GeometryInstance3D).visibility_range_end = view * 0.75
	for n in get_tree().get_nodes_in_group("chunk_far"):
		(n as GeometryInstance3D).visibility_range_end = view
	var text_range: Array[float] = [35.0, 60.0, 90.0]
	for n in get_tree().get_nodes_in_group("sign_text"):
		(n as GeometryInstance3D).visibility_range_end = text_range[level]
	if car != null:
		car.set("mirror_allowed", level >= 1)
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
	elif level < 2:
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
	if fps_avg < 28.0 and level > 0:
		low_t += delta
	else:
		low_t = 0.0
	if fps_avg > 55.0 and level < 2:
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
