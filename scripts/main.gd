extends Control
## Tela do Tile Flow. A regra mora em FlowModel, o 3D em Board3D e os sons em
## Sfx; aqui ficam o layout (em pixels de um plano virtual), o toque, o HUD e
## a "cola" entre eventos, efeitos e sons.

const SAVE_PATH := "user://save.cfg"

const GOLD := Color(1.0, 0.82, 0.35)
const PINK := Color(1.0, 0.42, 0.72)
const RED_SOFT := Color(1.0, 0.35, 0.35)
const COMBO_WORDS := ["Doce!", "Delícia!", "Incrível!", "Divino!", "Açucarado!"]
const COMBO_WINDOW := 2.6

var model := FlowModel.new()
var board := Board3D.new()
var sfx := Sfx.new()
var level := 1

# Layout do plano virtual (mesmas unidades do Control).
var loop_rect := Rect2()
var corner := 50.0
var cell := Vector2(80, 80)
var board_origin := Vector2.ZERO
var collector_rects: Array = []
var hud_h := 190.0
var picture_rect := Rect2()

var combo := 0
var combo_timer := 0.0
var was_warning := false
var picture_pulse := 0.0

var lbl_level: Label
var lbl_belt: Label
var lbl_left: Label
var lbl_hint: Label
var btn_restart: Button
var btn_sound: Button
var btn_music: Button
var panel: PanelContainer
var panel_title: Label
var panel_text: Label
var panel_btn: Button
var box_panel := StyleBoxFlat.new()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(sfx)
	board.host = self
	board.model = model
	add_child(board)
	box_panel.set_corner_radius_all(18)
	box_panel.set_border_width_all(3)
	box_panel.anti_aliasing = true
	_make_ui()
	model.absorbed.connect(board.on_absorbed)
	model.collector_done.connect(board.on_collector_done)
	model.won.connect(_on_won)
	model.lost.connect(_on_lost)
	resized.connect(func() -> void:
		_layout()
		board.build_level())
	_load()
	_start(level)


# ---------------------------------------------------------------- estado

func _start(lv: int) -> void:
	level = lv
	model.setup(lv)
	panel.visible = false
	combo = 0
	was_warning = false
	_layout()
	board.build_level()
	lbl_hint.visible = lv <= 2
	sfx.play("start")
	_update_hud()


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		level = int(cfg.get_value("progress", "level", 1))
		sfx.sound_on = bool(cfg.get_value("settings", "sound", true))
		sfx.music_on = bool(cfg.get_value("settings", "music", true))
	_refresh_toggles()


func _save(next_level: int) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "level", next_level)
	cfg.set_value("settings", "sound", sfx.sound_on)
	cfg.set_value("settings", "music", sfx.music_on)
	cfg.save(SAVE_PATH)


func _on_won() -> void:
	_save(level + 1)
	var text := "%d toques" % model.taps
	if level % Pictures.LEVELS_PER_CHAPTER == 0:
		text = "Imagem completa: %s!" % Pictures.image_for(level)["name"]
	board.confetti()
	sfx.play("win")
	Input.vibrate_handheld(80)
	var finished := level
	get_tree().create_timer(0.7).timeout.connect(func() -> void:
		_show_panel("Nível %d concluído!" % finished, text, "Próximo nível"))


func _on_lost() -> void:
	board.shake_camera(1.0)
	sfx.play("lose")
	Input.vibrate_handheld(200)
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		_show_panel("Esteira lotada!", "Nenhum doce da esteira servia às caixas.", "Tentar de novo"))


func _on_panel_button() -> void:
	if model.state == "won":
		_start(level + 1)
	else:
		_start(level)


# ---------------------------------------------------- avisos vindos do 3D

func on_candy_on_belt() -> void:
	sfx.play("land", randf_range(0.95, 1.08), -4.0)


func on_candy_landed(_c: int, count: int) -> void:
	sfx.play("ding%d" % clampi(count - 1, 0, 2))
	Input.vibrate_handheld(10)


func on_collector_closed(_c: int) -> void:
	combo = combo + 1 if combo_timer > 0.0 else 1
	combo_timer = COMBO_WINDOW
	sfx.play("done%d" % clampi(combo - 1, 0, 3))
	Input.vibrate_handheld(30)
	picture_pulse = 1.0
	if combo >= 2:
		_float_text(COMBO_WORDS[clampi(combo - 2, 0, COMBO_WORDS.size() - 1)] + "  x%d" % combo, combo)
	_update_hud()


# ---------------------------------------------------------------- layout

func _layout() -> void:
	var s := size
	if s.x <= 0:
		return
	hud_h = 190.0
	var collectors_h := 200.0
	# Área disponível para esteira + tabuleiro.
	var avail := Rect2(Vector2(40, hud_h + 10), Vector2(s.x - 80, s.y - hud_h - collectors_h - 70))
	corner = 60.0
	var p := LevelGen.params(level)
	var cols: float = p["cols"]
	var rows: float = p["rows"]
	var cw_cell := minf((avail.size.x - 124) / (cols + 0.3), (avail.size.y - 124) / (rows + 0.3))
	cw_cell = minf(cw_cell, 96.0)
	cell = Vector2(cw_cell, cw_cell)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for t in model.tiles:
		var tp: Vector2 = t["pos"]
		lo = lo.min(tp * cell)
		hi = hi.max((tp + Vector2.ONE) * cell)
	if model.tiles.is_empty():
		lo = Vector2.ZERO
		hi = Vector2(cols, rows) * cell
	# A esteira abraça o tabuleiro: largura toda, altura só a necessária.
	var loop_h := clampf((hi.y - lo.y) + 150.0, 420.0, avail.size.y)
	loop_rect = Rect2(Vector2(avail.position.x, avail.end.y - loop_h), Vector2(avail.size.x, loop_h))
	board_origin = loop_rect.get_center() - (lo + hi) / 2.0

	collector_rects.clear()
	var cw := minf(196.0, (s.x - 90) / 3.0)
	var ch := 150.0
	var gap := (s.x - cw * 3) / 4.0
	var cy := loop_rect.end.y + 52
	var fracs := PackedFloat32Array()
	for i in FlowModel.ACTIVE:
		var r := Rect2(Vector2(gap + i * (cw + gap), cy), Vector2(cw, ch))
		collector_rects.append(r)
		fracs.append(_frac_on_bottom(r.get_center().x))
	model.collector_frac = fracs

	picture_rect = Rect2(Vector2(s.x / 2 - 62, 22), Vector2(124, 124))
	lbl_level.position = Vector2(28, 24)
	lbl_belt.position = Vector2(28, 84)
	lbl_left.position = Vector2(s.x - 28 - 220, 96)
	lbl_left.size = Vector2(220, 40)
	btn_restart.position = Vector2(s.x - 28 - 64, 22)
	btn_music.position = Vector2(s.x - 28 - 64 * 2 - 10, 22)
	btn_sound.position = Vector2(s.x - 28 - 64 * 3 - 20, 22)
	lbl_hint.position = Vector2(30, s.y - 46)
	lbl_hint.size = Vector2(s.x - 60, 30)
	panel.position = Vector2(s.x * 0.09, s.y * 0.33)
	panel.size = Vector2(s.x * 0.82, 0)


func content_rect() -> Rect2:
	var r := loop_rect.grow(40)
	for c in collector_rects:
		r = r.merge(c as Rect2)
	return r


func screen_rect_for_3d() -> Rect2:
	return Rect2(Vector2(8, hud_h - 26), Vector2(size.x - 16, size.y - hud_h + 26 - 50))


func tile_center(id: int) -> Vector2:
	var pos: Vector2 = model.tiles[id]["pos"]
	return board_origin + pos * cell + cell / 2.0


# ------------------------------------------------- geometria do laço

func _segments() -> Array:
	var w := loop_rect.size.x - 2 * corner
	var h := loop_rect.size.y - 2 * corner
	var arc := PI * corner / 2.0
	return [w, arc, h, arc, w, arc, h, arc]


func _perimeter() -> float:
	var total := 0.0
	for l in _segments():
		total += l
	return total


func point_at(frac: float) -> Vector2:
	var r := loop_rect
	var c := corner
	var d := fposmod(frac, 1.0) * _perimeter()
	var seg := _segments()
	var i := 0
	while i < 7 and d > seg[i]:
		d -= seg[i]
		i += 1
	var t: float = d / seg[i] if seg[i] > 0 else 0.0
	match i:
		0: return Vector2(r.position.x + c + d, r.position.y)
		1: return _arc(Vector2(r.end.x - c, r.position.y + c), -PI / 2 + t * PI / 2)
		2: return Vector2(r.end.x, r.position.y + c + d)
		3: return _arc(Vector2(r.end.x - c, r.end.y - c), t * PI / 2)
		4: return Vector2(r.end.x - c - d, r.end.y)
		5: return _arc(Vector2(r.position.x + c, r.end.y - c), PI / 2 + t * PI / 2)
		6: return Vector2(r.position.x, r.end.y - c - d)
		_: return _arc(Vector2(r.position.x + c, r.position.y + c), PI + t * PI / 2)


func _arc(center: Vector2, ang: float) -> Vector2:
	return center + Vector2(cos(ang), sin(ang)) * corner


func _frac_on_bottom(x: float) -> float:
	var seg := _segments()
	var before: float = seg[0] + seg[1] + seg[2] + seg[3]
	return (before + (loop_rect.end.x - corner - x)) / _perimeter()


func _frac_near(p: Vector2) -> float:
	var best := 0.0
	var best_d := INF
	for i in 160:
		var f := i / 160.0
		var d := point_at(f).distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = f
	return best


# ---------------------------------------------------------------- toque

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		tap_screen(event.position)
		accept_event()


func tap_screen(p: Vector2) -> void:
	if model.state != "playing" or panel.visible:
		return
	var id := board.pick(p)
	if id < 0:
		return
	if not model.is_free(id) or model.occupied() >= model.capacity:
		board.reject(id)
		sfx.play("reject")
		Input.vibrate_handheld(40)
		return
	var slot := model.empty_slot_near(_frac_near(tile_center(id)))
	slot = model.tap(id, slot)
	if slot >= 0:
		board.on_tap(id, slot)
		sfx.play("pop", randf_range(0.92, 1.12))
		Input.vibrate_handheld(12)
		lbl_hint.visible = false
		_update_hud()


# ---------------------------------------------------------------- quadro

func _process(delta: float) -> void:
	model.step(delta)
	combo_timer = maxf(0.0, combo_timer - delta)
	picture_pulse = maxf(0.0, picture_pulse - delta * 2.5)
	var occ := model.occupied()
	var warn := 0.0
	if occ >= model.capacity:
		warn = 1.0
	elif occ == model.capacity - 1:
		warn = 0.5
	board.set_warning(warn)
	if warn > 0.0 and not was_warning and model.state == "playing":
		sfx.play("warn")
	was_warning = warn > 0.0
	_update_hud()
	queue_redraw()


func _update_hud() -> void:
	lbl_level.text = "Nível %d" % level
	var occ := model.occupied()
	lbl_belt.text = "Esteira %d/%d" % [occ, model.capacity]
	lbl_belt.add_theme_color_override("font_color", RED_SOFT if occ >= model.capacity - 1 else Color(1, 0.92, 0.97))
	lbl_left.text = "Caixas: %d" % model.remaining_collectors()


func _level_fraction() -> float:
	var total := model.queue.size()
	if total == 0:
		return 0.0
	return float(total - model.remaining_collectors()) / total


func _draw() -> void:
	draw_rect(Rect2(0, 0, size.x, hud_h - 30), Color(0.12, 0.05, 0.17, 0.85))
	var r := picture_rect.grow(10 + picture_pulse * 8)
	box_panel.bg_color = Color(0.16, 0.07, 0.22)
	box_panel.border_color = GOLD.lerp(Color.WHITE, picture_pulse)
	draw_style_box(box_panel, r)
	Pictures.draw(self, level, Pictures.progress(level, _level_fraction()), picture_rect)


# ---------------------------------------------------------------- UI

func _label(sz: int, outline := 8) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(1, 0.94, 0.98))
	l.add_theme_color_override("font_outline_color", Color(0.25, 0.05, 0.25))
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _candy_button(text: String, color: Color, min_size: Vector2, font := 28) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_outline_color", color.darkened(0.5))
	b.add_theme_constant_override("outline_size", 6)
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color
		if state == "hover":
			sb.bg_color = color.lightened(0.1)
		elif state == "pressed":
			sb.bg_color = color.darkened(0.15)
		sb.set_corner_radius_all(22)
		sb.border_width_bottom = 2 if state == "pressed" else 6
		sb.border_color = color.darkened(0.35)
		sb.set_content_margin_all(10)
		sb.anti_aliasing = true
		b.add_theme_stylebox_override(state, sb)
	b.pressed.connect(func() -> void: sfx.play("pop", 1.2))
	add_child(b)
	return b


func _make_ui() -> void:
	lbl_level = _label(46, 10)
	lbl_belt = _label(28)
	lbl_left = _label(28)
	lbl_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_hint = _label(24, 6)
	lbl_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_hint.text = "Toque nos doces de cima. Não deixe a esteira lotar!"

	btn_restart = _candy_button("↻", PINK, Vector2(64, 64), 34)
	btn_restart.pressed.connect(func() -> void: _start(level))
	btn_music = _candy_button("♪", Color(0.45, 0.4, 0.95), Vector2(64, 64), 34)
	btn_music.pressed.connect(func() -> void:
		sfx.set_music(not sfx.music_on)
		_refresh_toggles()
		_save(level))
	btn_sound = _candy_button("♫", Color(0.2, 0.7, 0.85), Vector2(64, 64), 30)
	btn_sound.pressed.connect(func() -> void:
		sfx.sound_on = not sfx.sound_on
		_refresh_toggles()
		_save(level))

	panel = PanelContainer.new()
	var ps := StyleBoxFlat.new()
	ps.bg_color = Color(0.26, 0.1, 0.33, 0.97)
	ps.border_color = GOLD
	ps.set_border_width_all(5)
	ps.set_corner_radius_all(30)
	ps.set_content_margin_all(32)
	ps.shadow_color = Color(0, 0, 0, 0.45)
	ps.shadow_size = 18
	panel.add_theme_stylebox_override("panel", ps)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 22)
	panel.add_child(vb)
	panel_title = Label.new()
	panel_title.add_theme_font_size_override("font_size", 46)
	panel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_title.add_theme_color_override("font_color", GOLD)
	panel_title.add_theme_color_override("font_outline_color", Color(0.35, 0.1, 0.2))
	panel_title.add_theme_constant_override("outline_size", 10)
	panel_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(panel_title)
	panel_text = Label.new()
	panel_text.add_theme_font_size_override("font_size", 28)
	panel_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(panel_text)
	panel_btn = _candy_button("", Color(0.3, 0.8, 0.4), Vector2(0, 84), 34)
	remove_child(panel_btn)
	panel_btn.pressed.connect(_on_panel_button)
	vb.add_child(panel_btn)
	panel.visible = false
	add_child(panel)


func _refresh_toggles() -> void:
	if btn_sound == null:
		return
	btn_sound.modulate = Color.WHITE if sfx.sound_on else Color(1, 1, 1, 0.4)
	btn_music.modulate = Color.WHITE if sfx.music_on else Color(1, 1, 1, 0.4)


func _show_panel(title: String, text: String, button: String) -> void:
	panel_title.text = title
	panel_text.text = text
	panel_btn.text = button
	panel.visible = true
	panel.reset_size()
	panel.pivot_offset = panel.size / 2.0
	panel.scale = Vector2(0.6, 0.6)
	panel.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.2)


func _float_text(text: String, strength: int) -> void:
	var l := _label(40 + strength * 6, 12)
	l.text = text
	l.add_theme_color_override("font_color", GOLD.lerp(PINK, randf() * 0.5))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(size.x, 80)
	l.position = Vector2(0, size.y * 0.42)
	l.pivot_offset = l.size / 2.0
	l.scale = Vector2(0.3, 0.3)
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector2(1.15, 1.15), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector2.ONE, 0.1)
	tw.tween_interval(0.45)
	tw.parallel().tween_property(l, "position:y", l.position.y - 90, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.25)
	tw.tween_callback(l.queue_free)
