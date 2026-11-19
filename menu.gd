extends CanvasLayer
## Menu inicial: escolher o mapa, o ponto de partida (escolas de conducao primeiro),
## o tipo de percurso e o destino. Depois chama city_loader.start_game().

const MODES: Array = [
	["exame", "EXAME de condução (com examinador e relatório: aprovado / reprovado)"],
	["aula_rotunda", "Aula: rotundas"],
	["aula_prioridade", "Aula: prioridades (quem vem da direita)"],
	["aula_stop", "Aula: STOP e cedência"],
	["aula_subida", "Aula: subidas e descidas"],
	["aula_faixas", "Aula: escolher a faixa certa"],
	["ida_volta", "Ida e volta até ao destino escolhido"],
	["aleatorio", "Percursos aleatórios pela zona"],
	["livre", "Condução livre (sem percurso, as regras contam na mesma)"],
]
const POI_WORDS: Array[String] = ["centro de exames", "escola de condução", "supermercado", "centro comercial", "bomba de gasolina",
	"hospital", "estação", "universidade"]

var loader: Node
var maps: Array = []
var data: Dictionary = {}
var places: Array = []
var map_opt: OptionButton
var mode_opt: OptionButton
var style_opt: OptionButton
var start_list: ItemList
var dest_list: ItemList
var info: Label


func setup(l: Node, m: Array) -> void:
	loader = l
	maps = m
	layer = 10
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.05, 0.07, 0.95)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	box.add_child(_label("ConduzPT", 42, Color(1.0, 0.85, 0.2)))
	box.add_child(_label("Prepara o exame de condução nas ruas reais de Lisboa. Faz as aulas (ganha estrelas) e depois o exame.", 18, Color(0.8, 0.85, 0.9)))

	var row := HBoxContainer.new()
	row.add_child(_label("Mapa:  ", 20, Color.WHITE))
	map_opt = OptionButton.new()
	map_opt.add_theme_font_size_override("font_size", 20)
	for mp in maps:
		map_opt.add_item(str(mp["name"]))
	row.add_child(map_opt)
	box.add_child(row)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(cols)
	var c1 := VBoxContainer.new()
	c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(c1)
	c1.add_child(_label("Partida", 22, Color.WHITE))
	start_list = _list()
	c1.add_child(start_list)
	var c2 := VBoxContainer.new()
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(c2)
	c2.add_child(_label("Destino (para \"ida e volta\")", 22, Color.WHITE))
	dest_list = _list()
	c2.add_child(dest_list)

	var row2 := HBoxContainer.new()
	row2.add_child(_label("Percurso:  ", 20, Color.WHITE))
	mode_opt = OptionButton.new()
	mode_opt.add_theme_font_size_override("font_size", 20)
	var prog := _progress()
	for md in MODES:
		var t := str(md[1])
		var key := str(md[0])
		if key.begins_with("aula_"):
			var st := int(prog.get(key, 0))
			t += "   " + ("(%d/3 estrelas)" % st if st > 0 else "(nova)")
		elif key == "exame" and int(prog.get("exames", 0)) > 0:
			t += "   (aprovada %d de %d)" % [int(prog.get("aprovado", 0)), int(prog.get("exames", 0))]
		mode_opt.add_item(t)
	row2.add_child(mode_opt)
	box.add_child(row2)

	var row3 := HBoxContainer.new()
	row3.add_child(_label("Estilo gráfico:  ", 20, Color.WHITE))
	style_opt = OptionButton.new()
	style_opt.add_theme_font_size_override("font_size", 20)
	style_opt.add_item("Realista")
	style_opt.add_item("Anime (cel-shading, tipo Genshin / Zelda)")
	if FileAccess.file_exists("user://estilo.txt") and FileAccess.get_file_as_string("user://estilo.txt") == "anime":
		style_opt.select(1)
	row3.add_child(style_opt)
	box.add_child(row3)

	var go := Button.new()
	go.text = "  Começar a conduzir  (Enter)  "
	go.add_theme_font_size_override("font_size", 26)
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	go.pressed.connect(_on_go)
	# o botao fica logo no topo (com a janela pequena, em baixo ficava escondido)
	box.add_child(go)
	box.move_child(go, 2)
	info = _label("", 16, Color(0.7, 0.75, 0.8))
	box.add_child(info)

	map_opt.item_selected.connect(_on_map)
	_on_map(0)


var started := false


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and (k.physical_keycode == KEY_ENTER or k.physical_keycode == KEY_KP_ENTER):
		_on_go()


func _progress() -> Dictionary:
	if not FileAccess.file_exists("user://progresso.json"):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string("user://progresso.json"))
	return d if d is Dictionary else {}


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _list() -> ItemList:
	var it := ItemList.new()
	it.custom_minimum_size = Vector2(300.0, 120.0)
	it.size_flags_vertical = Control.SIZE_EXPAND_FILL
	it.add_theme_font_size_override("font_size", 17)
	return it


func _on_map(idx: int) -> void:
	info.text = "A ler o mapa..."
	data = loader.call("load_map", str(maps[idx]["path"]))
	places = data.get("places", [])
	start_list.clear()
	dest_list.clear()
	var start_sel := 0
	var dest_sel := mini(1, maxi(places.size() - 1, 0))
	var found_school := false
	var found_shop := false
	for i in range(places.size()):
		var pl: Dictionary = places[i]
		var kind := str(pl.get("kind", ""))
		var t := str(pl["name"])
		if POI_WORDS.has(kind):
			t += "  (" + kind + ")"
		start_list.add_item(t)
		dest_list.add_item(t)
		var low := t.to_lower()
		if not found_school and (kind == "centro de exames" or kind == "escola de condução" or low.contains("pedro iv")):
			start_sel = i
			found_school = kind == "centro de exames" or kind == "escola de condução"
		if not found_shop and (low.contains("continente") or kind == "supermercado" or kind == "centro comercial"):
			dest_sel = i
			found_shop = low.contains("continente")
	if places.size() > 0:
		start_list.select(start_sel)
		start_list.ensure_current_is_visible()
		dest_list.select(dest_sel)
	var n_roads: Array = data.get("roads", [])
	var n_bld: Array = data.get("buildings", [])
	var n_sig: Array = data.get("signals", [])
	info.text = "%d ruas, %d edifícios, %d semáforos. Escolhe e carrega em \"Começar\"." % [n_roads.size(), n_bld.size(), n_sig.size()]


func _on_go() -> void:
	if started:
		return
	started = true
	var style := "anime" if style_opt.selected == 1 else "realista"
	var fs := FileAccess.open("user://estilo.txt", FileAccess.WRITE)   # lembra a escolha
	if fs != null:
		fs.store_string(style)
	var choice := {"mode": str(MODES[mode_opt.selected][0]), "start": Vector2.ZERO, "start_label": "",
		"dest": Vector2.ZERO, "dest_label": "", "style": style}
	var s_items := start_list.get_selected_items()
	var d_items := dest_list.get_selected_items()
	if s_items.size() > 0:
		var pl: Dictionary = places[s_items[0]]
		choice["start"] = Vector2(float(pl["pos"][0]), float(pl["pos"][1]))
		choice["start_label"] = str(pl["name"])
	if d_items.size() > 0:
		var pd: Dictionary = places[d_items[0]]
		choice["dest"] = Vector2(float(pd["pos"][0]), float(pd["pos"][1]))
		choice["dest_label"] = str(pd["name"])
	info.text = "A construir a cidade... (pode demorar uns segundos)"
	await get_tree().process_frame
	await get_tree().process_frame
	loader.call("start_game", data, choice)
	queue_free()
