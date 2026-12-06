extends Control
## Tela do Tile Flow: tabuleiro em camadas, esteira em laço ao redor e
## coletores embaixo. Toda a regra mora em FlowModel; aqui só desenho,
## toque e animação.

const SAVE_PATH := "user://save.cfg"

const BG := Color(0.17, 0.09, 0.22)
const BELT := Color(0.1, 0.06, 0.13)
const BELT_EDGE := Color(0.95, 0.55, 0.75)
const BELT_LINE := Color(0.2, 0.12, 0.25)
const GOLD := Color(0.95, 0.75, 0.3)
const RED_SOFT := Color(0.85, 0.3, 0.25)

const FLY_TIME := 0.22
const DROP_TIME := 0.25

var model := FlowModel.new()
var level := 1

# Layout (recalculado a cada mudança de tamanho).
var loop_rect := Rect2()
var corner := 46.0
var cell := Vector2(70, 90)
var board_origin := Vector2.ZERO
var layer_shift := Vector2(-5, -7)
var belt_tile := Vector2(46, 60)
var collector_rects: Array = []
var hud_h := 170.0
var picture_rect := Rect2()

# Animações.
var arriving := {}      ## slot -> {"from": Vector2, "t": float}
var drops: Array = []   ## {"kind", "from", "to", "t"}
var flashes := {}       ## coletor -> tempo restante
var shake := 0.0
var shake_tile := -1

var box_face := StyleBoxFlat.new()
var box_shadow := StyleBoxFlat.new()
var box_panel := StyleBoxFlat.new()

var lbl_level: Label
var lbl_belt: Label
var lbl_left: Label
var lbl_hint: Label
var btn_restart: Button
var panel: PanelContainer
var panel_title: Label
var panel_text: Label
var panel_btn: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_make_styles()
	_make_ui()
	model.absorbed.connect(_on_absorbed)
	model.collector_done.connect(_on_collector_done)
	model.won.connect(_on_won)
	model.lost.connect(_on_lost)
	resized.connect(_layout)
	level = _load_level()
	_start(level)


# ---------------------------------------------------------------- estado

func _start(lv: int) -> void:
	level = lv
	model.setup(lv)
	arriving.clear()
	drops.clear()
	flashes.clear()
	panel.visible = false
	_layout()
	lbl_hint.visible = lv <= 2
	_update_hud()


func _load_level() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		return int(cfg.get_value("progress", "level", 1))
	return 1


func _save_level(lv: int) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "level", lv)
	cfg.save(SAVE_PATH)


func _on_won() -> void:
	_save_level(level + 1)
	var text := "%d toques" % model.taps
	if level % Pictures.LEVELS_PER_CHAPTER == 0:
		text = "Imagem completa: %s!" % Pictures.image_for(level)["name"]
	_show_panel("Nível %d concluído!" % level, text, "Próximo nível")
	Input.vibrate_handheld(60)


func _on_lost() -> void:
	_show_panel("Esteira lotada", "Nenhum doce da esteira servia às caixas.", "Tentar de novo")
	Input.vibrate_handheld(150)


func _on_panel_button() -> void:
	if model.state == "won":
		_start(level + 1)
	else:
		_start(level)


# ---------------------------------------------------------------- layout

func _layout() -> void:
	var s := size
	if s.x <= 0:
		return
	hud_h = 170.0
	var collectors_h := 190.0
	loop_rect = Rect2(Vector2(26, hud_h), Vector2(s.x - 52, s.y - hud_h - collectors_h - 30))
	corner = 46.0

	# Coletores abaixo do trecho de baixo da esteira.
	collector_rects.clear()
	var cw := minf(190.0, (s.x - 80) / 3.0)
	var ch := 150.0
	var gap := (s.x - cw * 3) / 4.0
	var cy := loop_rect.end.y + 30
	var fracs := PackedFloat32Array()
	for i in FlowModel.ACTIVE:
		var r := Rect2(Vector2(gap + i * (cw + gap), cy), Vector2(cw, ch))
		collector_rects.append(r)
		fracs.append(_frac_on_bottom(r.get_center().x))
	model.collector_frac = fracs

	# Tabuleiro centrado dentro do laço.
	var p := LevelGen.params(level)
	var cols: float = p["cols"]
	var rows: float = p["rows"]
	var inner := loop_rect.grow(-58)
	var cw_cell := minf(inner.size.x / (cols + 0.4), inner.size.y / (rows + 0.4))
	cw_cell = minf(cw_cell, 84.0)
	cell = Vector2(cw_cell, cw_cell)
	layer_shift = Vector2(-cw_cell * 0.08, -cw_cell * 0.1)
	# Centraliza pelas peças que existem de fato (camadas deslocam meia célula).
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for t in model.tiles:
		var tp: Vector2 = t["pos"]
		var shift: Vector2 = layer_shift * float(t["layer"])
		lo = lo.min(tp * cell + shift)
		hi = hi.max((tp + Vector2.ONE) * cell + shift)
	if model.tiles.is_empty():
		lo = Vector2.ZERO
		hi = Vector2(cols, rows) * cell
	board_origin = inner.get_center() - (lo + hi) / 2.0
	belt_tile = Vector2(50, 50)

	lbl_level.position = Vector2(26, 26)
	lbl_belt.position = Vector2(26, 80)
	lbl_left.position = Vector2(s.x - 330, 90)
	lbl_left.size = Vector2(300, 40)
	btn_restart.position = Vector2(s.x - 26 - 150, 26)
	picture_rect = Rect2(Vector2(s.x / 2 - 60, 18), Vector2(120, 120))
	lbl_hint.position = Vector2(30, s.y - 30 - 26)
	lbl_hint.size = Vector2(s.x - 60, 26)
	panel.position = Vector2(s.x * 0.1, s.y * 0.36)
	panel.size = Vector2(s.x * 0.8, 0)


# ------------------------------------------------- geometria do laço
# O laço é um retângulo arredondado percorrido no sentido horário a partir
# do canto superior esquerdo do trecho de cima.

func _segments() -> Array:
	var r := loop_rect
	var c := corner
	var w := r.size.x - 2 * c
	var h := r.size.y - 2 * c
	var arc := PI * c / 2.0
	return [w, arc, h, arc, w, arc, h, arc]


func _perimeter() -> float:
	var total := 0.0
	for l in _segments():
		total += l
	return total


func _point_at(frac: float) -> Vector2:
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
	var d := before + (loop_rect.end.x - corner - x)
	return d / _perimeter()


func _frac_near(p: Vector2) -> float:
	var best := 0.0
	var best_d := INF
	for i in 120:
		var f := i / 120.0
		var d := _point_at(f).distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = f
	return best


# ------------------------------------------------------- tabuleiro

func _tile_rect(t: Dictionary) -> Rect2:
	var pos: Vector2 = t["pos"]
	var layer: int = t["layer"]
	var tl := board_origin + pos * cell + layer_shift * layer
	return Rect2(tl + Vector2(2, 2), cell - Vector2(4, 4))


func _draw_order() -> Array:
	var ids: Array = []
	for i in model.tiles.size():
		if not model.gone.has(i):
			ids.append(i)
	ids.sort_custom(func(a: int, b: int) -> bool:
		var ta: Dictionary = model.tiles[a]
		var tb: Dictionary = model.tiles[b]
		if ta["layer"] != tb["layer"]:
			return ta["layer"] < tb["layer"]
		var pa: Vector2 = ta["pos"]
		var pb: Vector2 = tb["pos"]
		if pa.y != pb.y:
			return pa.y < pb.y
		return pa.x < pb.x)
	return ids


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_tap_at(event.position)
		accept_event()


func _tap_at(p: Vector2) -> void:
	if model.state != "playing":
		return
	var ids := _draw_order()
	ids.reverse()
	for id in ids:
		var t: Dictionary = model.tiles[id]
		if not _tile_rect(t).has_point(p):
			continue
		if not model.is_free(id):
			_reject(id)
			return
		if model.occupied() >= model.capacity:
			_reject(id)
			return
		var from := _tile_rect(t).get_center()
		var slot := model.empty_slot_near(_frac_near(from))
		slot = model.tap(id, slot)
		if slot >= 0:
			arriving[slot] = {"from": from, "t": 0.0}
			Input.vibrate_handheld(12)
			_update_hud()
		return


func _reject(id: int) -> void:
	shake = 0.25
	shake_tile = id


# ------------------------------------------------------- eventos

func _on_absorbed(slot: int, c: int, kind: int) -> void:
	var from := _point_at(model.slot_frac(slot))
	if arriving.has(slot):
		arriving.erase(slot)
	var r: Rect2 = collector_rects[c]
	var count := model.collector_count[c]
	drops.append({"kind": kind, "from": from, "to": _collector_slot_center(r, count - 1 if count > 0 else 2), "t": 0.0})
	_update_hud()


func _on_collector_done(c: int, _next_kind: int) -> void:
	flashes[c] = 0.4
	Input.vibrate_handheld(35)
	_update_hud()


# ------------------------------------------------------- frame

func _process(delta: float) -> void:
	model.step(delta)
	for s in arriving.keys():
		arriving[s]["t"] += delta
		if arriving[s]["t"] >= FLY_TIME:
			arriving.erase(s)
	for d in drops:
		d["t"] += delta
	drops = drops.filter(func(d: Dictionary) -> bool: return d["t"] < DROP_TIME)
	for c in flashes.keys():
		flashes[c] -= delta
		if flashes[c] <= 0:
			flashes.erase(c)
	shake = maxf(0.0, shake - delta)
	_update_hud()
	queue_redraw()


func _update_hud() -> void:
	lbl_level.text = "Nível %d" % level
	var occ := model.occupied()
	lbl_belt.text = "Esteira %d/%d" % [occ, model.capacity]
	lbl_belt.add_theme_color_override("font_color", RED_SOFT if occ >= model.capacity - 1 else Color(0.85, 0.9, 0.85))
	lbl_left.text = "Caixas: %d" % model.remaining_collectors()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	_draw_picture()
	_draw_belt()
	_draw_board()
	_draw_belt_tiles()
	_draw_collectors()
	for d in drops:
		var k := ease(d["t"] / DROP_TIME, -2.0)
		var pos: Vector2 = (d["from"] as Vector2).lerp(d["to"], k)
		_draw_tile(Rect2(pos - belt_tile / 2, belt_tile), d["kind"], false, 2.0)


func _level_fraction() -> float:
	var total := model.queue.size()
	if total == 0:
		return 0.0
	return float(total - model.remaining_collectors()) / total


func _draw_picture() -> void:
	box_panel.bg_color = Color(0.1, 0.05, 0.13)
	box_panel.border_color = Color(GOLD, 0.6)
	draw_style_box(box_panel, picture_rect.grow(8))
	Pictures.draw(self, level, Pictures.progress(level, _level_fraction()), picture_rect)


func _draw_belt() -> void:
	var pts := PackedVector2Array()
	for i in 401:
		pts.append(_point_at(i / 400.0))
	draw_polyline(pts, BELT_EDGE, 76.0, true)
	draw_polyline(pts, BELT, 64.0, true)
	# Listras que andam com a esteira.
	var n := 64
	var shift := fposmod(model.offset / model.slots.size(), 1.0)
	for i in n:
		var f := (i + shift * n) / n
		var p := _point_at(f)
		var q := _point_at(f + 0.002)
		var dir := (q - p).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		draw_line(p - nrm * 28, p + nrm * 28, BELT_LINE, 3.0)
	# Marca dos coletores na esteira.
	for c in collector_rects.size():
		var p := _point_at(model.collector_frac[c])
		draw_line(p + Vector2(0, 30), (collector_rects[c] as Rect2).get_center() - Vector2(0, 75), Color(GOLD, 0.35), 4.0)


func _draw_board() -> void:
	var t_shake := Vector2(sin(shake * 60.0) * 6.0 * (shake / 0.25), 0)
	for id in _draw_order():
		var t: Dictionary = model.tiles[id]
		var r := _tile_rect(t)
		if id == shake_tile and shake > 0:
			r.position += t_shake
		_draw_tile(r, t["kind"], not model.is_free(id), float(t["layer"]) + 2.0)


func _draw_belt_tiles() -> void:
	for i in model.slots.size():
		var k := model.slots[i]
		if k < 0:
			continue
		var pos := _point_at(model.slot_frac(i))
		if arriving.has(i):
			var a: Dictionary = arriving[i]
			var e := ease(a["t"] / FLY_TIME, -2.0)
			pos = (a["from"] as Vector2).lerp(pos, e)
		_draw_tile(Rect2(pos - belt_tile / 2, belt_tile), k, false, 2.0)


func _collector_slot_center(r: Rect2, i: int) -> Vector2:
	var w := r.size.x / 3.0
	return Vector2(r.position.x + w * (i + 0.5), r.end.y - 34)


func _draw_collectors() -> void:
	for c in collector_rects.size():
		var r: Rect2 = collector_rects[c]
		var kind := model.collector_kind[c]
		box_panel.bg_color = CandyPainter.color(kind).darkened(0.62) if kind >= 0 else Color(0.12, 0.07, 0.16)
		box_panel.border_color = GOLD if flashes.has(c) else Color(1, 1, 1, 0.18)
		draw_style_box(box_panel, r)
		if kind < 0:
			continue
		# Desenho pedido.
		var big := Vector2(60, 60)
		_draw_tile(Rect2(Vector2(r.get_center().x - big.x / 2, r.position.y + 12), big), kind, false, 2.0)
		# Vagas: cheias ou vazias.
		for i in FlowModel.NEED:
			var cpos := _collector_slot_center(r, i)
			if i < model.collector_count[c]:
				var mini := Vector2(38, 38)
				_draw_tile(Rect2(cpos - mini / 2, mini), kind, false, 1.0)
			else:
				draw_circle(cpos, 14, Color(0, 0, 0, 0.25))
				draw_arc(cpos, 14, 0, TAU, 24, Color(1, 1, 1, 0.18), 2.0)


func _draw_tile(r: Rect2, kind: int, dim: bool, depth: float) -> void:
	var dvec := Vector2(depth * 1.2, depth * 1.6)
	draw_style_box(box_shadow, Rect2(r.position + dvec + Vector2(1, 2), r.size))
	CandyPainter.paint(self, kind, r, dim)


# ------------------------------------------------------- UI

func _make_styles() -> void:
	for b in [box_face, box_shadow]:
		(b as StyleBoxFlat).set_corner_radius_all(8)
		(b as StyleBoxFlat).anti_aliasing = true
	box_shadow.set_corner_radius_all(14)
	box_shadow.bg_color = Color(0, 0, 0, 0.3)
	box_panel.set_corner_radius_all(16)
	box_panel.set_border_width_all(3)
	box_panel.anti_aliasing = true


func _label(sz: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(0.92, 0.95, 0.9))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _make_ui() -> void:
	lbl_level = _label(40)
	lbl_belt = _label(26)
	lbl_left = _label(26)
	lbl_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_hint = _label(20)
	lbl_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_hint.text = "Toque nos doces livres. Não deixe a esteira lotar!"
	lbl_hint.add_theme_color_override("font_color", Color(0.85, 0.9, 0.85, 0.75))

	btn_restart = Button.new()
	btn_restart.text = "Reiniciar"
	btn_restart.custom_minimum_size = Vector2(150, 54)
	btn_restart.add_theme_font_size_override("font_size", 24)
	btn_restart.pressed.connect(func() -> void: _start(level))
	add_child(btn_restart)

	panel = PanelContainer.new()
	var ps := StyleBoxFlat.new()
	ps.bg_color = Color(0.2, 0.1, 0.26, 0.97)
	ps.border_color = GOLD
	ps.set_border_width_all(3)
	ps.set_corner_radius_all(22)
	ps.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", ps)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	panel.add_child(vb)
	panel_title = Label.new()
	panel_title.add_theme_font_size_override("font_size", 40)
	panel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_title.add_theme_color_override("font_color", GOLD)
	vb.add_child(panel_title)
	panel_text = Label.new()
	panel_text.add_theme_font_size_override("font_size", 24)
	panel_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(panel_text)
	panel_btn = Button.new()
	panel_btn.custom_minimum_size = Vector2(0, 70)
	panel_btn.add_theme_font_size_override("font_size", 30)
	panel_btn.pressed.connect(_on_panel_button)
	vb.add_child(panel_btn)
	panel.visible = false
	add_child(panel)


func _show_panel(title: String, text: String, button: String) -> void:
	panel_title.text = title
	panel_text.text = text
	panel_btn.text = button
	panel.visible = true
	panel.reset_size()
