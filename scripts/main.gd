extends Control
## Tela do Sugar Loop. A regra mora em FlowModel, o 3D em Board3D, os sons em
## Sfx, a economia em SaveData e anúncios/compras em Monetization. Aqui ficam
## o layout (em pixels de um plano virtual), o toque, o HUD, as telas modais e
## a ligação entre eventos, efeitos e sons.

const GOLD := Color(1.0, 0.82, 0.35)
const PINK := Color(1.0, 0.42, 0.72)
const GREEN := Color(0.3, 0.8, 0.4)
const BLUE := Color(0.25, 0.6, 0.95)
const PURPLE := Color(0.55, 0.4, 0.95)
const GRAY := Color(0.45, 0.4, 0.55)
const RED_SOFT := Color(1.0, 0.35, 0.35)
const COMBO_WORDS := ["Doce!", "Delícia!", "Incrível!", "Divino!", "Açucarado!"]
const COMBO_WINDOW := 2.6
const BOOSTER_INFO := {
	"undo": {"name": "Desfazer", "icon": "↶", "color": Color(0.25, 0.6, 0.95), "hint": "Devolve ao tabuleiro o último doce da esteira."},
	"magnet": {"name": "Ímã", "icon": "✦", "color": Color(0.95, 0.35, 0.5), "hint": "Puxa direto para as caixas os doces livres que elas pedem."},
	"space": {"name": "Espaço", "icon": "+2", "color": Color(0.3, 0.75, 0.45), "hint": "+2 lugares na esteira até o fim do nível."},
}
const FREE_COINS := 25
const FREE_COINS_PER_SESSION := 5

var model := FlowModel.new()
var board := Board3D.new()
var sfx := Sfx.new()
var save := SaveData.new()
var mon := Monetization.new()
var tut := Tutorial.new()
var notifier := Notifier.new()
var level := 1

# Layout do plano virtual (mesmas unidades do Control).
var loop_rect := Rect2()
var corner := 50.0
var cell := Vector2(80, 80)
var board_origin := Vector2.ZERO
var collector_rects: Array = []
var hud_h := 200.0
var booster_h := 120.0
var picture_rect := Rect2()

var combo := 0
var combo_timer := 0.0
var was_warning := false
var picture_pulse := 0.0
var free_coins_left := FREE_COINS_PER_SESSION
var level_coins := 0
var tip_timer := 0.0

var lbl_level: Label
var lbl_lives: Label
var lbl_status: Label
var lbl_hint: Label
var btn_coins: Button
var btn_restart: Button
var btn_menu: Button
var booster_buttons := {}
var modal: Control
var box_panel := StyleBoxFlat.new()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	RemoteConfig.load_overrides()
	save.load_file()
	save.sessions += 1
	save.save_file()
	add_child(sfx)
	sfx.sound_on = save.sound
	sfx.music_on = save.music
	mon.save = save
	mon.sfx = sfx
	add_child(mon)
	notifier.save = save
	add_child(notifier)
	notifier.permission_changed.connect(func(granted: bool) -> void:
		save.notif_on = granted
		save.save_file())
	# Pede a permissão de notificações no primeiro acesso (uma única vez).
	notifier.initialized.connect(func() -> void:
		if not save.notif_asked and not notifier.has_permission():
			save.notif_asked = true
			save.save_file()
			notifier.request_permission())
	board.host = self
	board.model = model
	add_child(board)
	box_panel.set_corner_radius_all(18)
	box_panel.set_border_width_all(3)
	box_panel.anti_aliasing = true
	_make_ui()
	tut.main = self
	tut.save = save
	add_child(tut)
	model.absorbed.connect(board.on_absorbed)
	model.collector_done.connect(board.on_collector_done)
	model.returned.connect(board.on_returned)
	model.magnet_pulled.connect(board.on_magnet)
	model.wrap_changed.connect(func(id: int, left: int) -> void:
		board.on_wrap_changed(id, left)
		if left <= 0:
			sfx.play("magic", 1.3, -4.0)
			board.refresh_dim())
	model.rainbow_used.connect(func(slot: int, c: int, pulled: Array) -> void:
		board.on_rainbow_used(slot, c, pulled)
		sfx.play("magic", 0.9)
		if not pulled.is_empty():
			_float_text("Arco-íris!", 1))
	model.won.connect(_on_won)
	model.lost.connect(_on_lost)
	mon.purchased.connect(func(_sku: String) -> void:
		sfx.play("coin")
		_refresh_hud())
	resized.connect(func() -> void:
		_layout()
		board.build_level())
	level = save.level
	_start(level)
	if save.daily_available() and not save.first_launch:
		_show_daily()


func is_paused() -> bool:
	return modal != null


# ---------------------------------------------------------------- partida

func _start(lv: int) -> void:
	level = lv
	model.setup(lv)
	_close_modal()
	combo = 0
	was_warning = false
	level_coins = 0
	_layout()
	board.build_level()
	lbl_hint.visible = false
	tut.clear()
	sfx.play("start")
	_refresh_hud()
	if not save.can_play():
		_show_no_lives()
		return
	if LevelGen.is_hard(lv):
		get_tree().create_timer(0.6).timeout.connect(func() -> void:
			_float_text("Nível difícil!", 2, RED_SOFT))
	_level_tips()
	_maybe_offer()


## Apresenta cada obstáculo na primeira vez que um deles fica livre.
func _obstacle_tips() -> void:
	if model.state != "playing" or is_paused() or tut.active():
		return
	if tut.seen("rainbow") and tut.seen("wrapped"):
		return
	for id in model.tiles.size():
		if not board._tile_nodes.has(id) or not model.is_free(id):
			continue
		if model.tiles[id]["rainbow"] and tut.tip("rainbow", "Doce arco-íris! Ao passar por uma caixa, ele puxa da esteira os doces daquela cor.", id, Vector2(-1, -1), 7.0):
			return
		if model.is_wrapped(id) and tut.tip("wrapped", "Doce embrulhado! O número mostra quantas caixas você precisa fechar para abri-lo.", id, Vector2(-1, -1), 7.0):
			return


func _level_tips() -> void:
	if level == 1:
		var order: Array = LevelGen.generate(level)["order"]
		get_tree().create_timer(0.9).timeout.connect(func() -> void:
			tut.tip("first_tap", "Toque neste doce!", int(order[0])))
	elif level >= 3 and not tut.seen("booster"):
		var b: Button = booster_buttons["magnet"]
		if tut.tip("booster", "Presente: 1 Ímã! Ele puxa direto para as caixas os doces que elas pedem.", -1, b.position + b.size / 2.0, 6.0):
			save.boosters["magnet"] += 1
			save.save_file()


func _on_won() -> void:
	level_coins = RemoteConfig.num("coins_per_win")
	if LevelGen.is_hard(level):
		level_coins += RemoteConfig.num("coins_hard_bonus")
	save.coins += level_coins
	save.level = level + 1
	save.save_file()
	board.confetti()
	sfx.play("win")
	Input.vibrate_handheld(80)
	mon.log_event("level_win", {"level": level, "taps": model.taps, "revives": model.revives})
	get_tree().create_timer(0.7).timeout.connect(_show_win)


func _on_lost() -> void:
	board.shake_camera(1.0)
	sfx.play("lose")
	Input.vibrate_handheld(200)
	mon.log_event("level_lost", {"level": level, "revives": model.revives})
	get_tree().create_timer(0.5).timeout.connect(_show_lose)


func _next_level() -> void:
	var go := func() -> void: _start(level + 1)
	if mon.can_show_interstitial(level, true):
		mon.show_interstitial(go)
	else:
		go.call()


func _give_up() -> void:
	save.lose_life()
	save.save_file()
	_refresh_hud()
	_start(level)


# ---------------------------------------------------------------- boosters

func _use_booster(key: String) -> void:
	if is_paused() or model.state != "playing":
		return
	var info: Dictionary = BOOSTER_INFO[key]
	if not _booster_usable(key):
		sfx.play("reject")
		_float_text(_booster_unusable_text(key), 0, Color(1, 1, 1))
		return
	if int(save.boosters[key]) <= 0:
		var cost := RemoteConfig.num("cost_" + key)
		if save.coins >= cost:
			_confirm_buy_booster(key, cost)
		else:
			_show_booster_offer(key)
		return
	save.boosters[key] -= 1
	save.save_file()
	_apply_booster(key)
	mon.log_event("booster", {"key": key, "level": level})
	_float_text(str(info["name"]) + "!", 1, info["color"])


func _apply_booster(key: String) -> void:
	sfx.play("magic")
	Input.vibrate_handheld(25)
	match key:
		"undo":
			model.undo()
		"magnet":
			model.magnet()
		"space":
			model.add_capacity(2)
			board.belt_sparkle()
	_refresh_hud()


func _booster_usable(key: String) -> bool:
	match key:
		"undo":
			return model.can_undo()
		"magnet":
			return model.can_magnet()
		"space":
			return model.capacity < model.slots.size() - 2
	return false


func _booster_unusable_text(key: String) -> String:
	match key:
		"undo":
			return "Nada para desfazer"
		"magnet":
			return "Nenhum doce livre serve agora"
	return "Esteira no máximo"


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
	tut.tip("first_close", "3 doces iguais fecham a caixa e pintam a imagem lá em cima!", -1, picture_rect.get_center(), 4.5)
	if combo >= 2:
		_float_text(COMBO_WORDS[clampi(combo - 2, 0, COMBO_WORDS.size() - 1)] + "  x%d" % combo, combo)
	_refresh_hud()


# ---------------------------------------------------------------- layout

func _layout() -> void:
	var s := size
	if s.x <= 0:
		return
	hud_h = 200.0
	booster_h = 120.0
	var collectors_h := 190.0
	var avail := Rect2(Vector2(40, hud_h + 10), Vector2(s.x - 80, s.y - hud_h - collectors_h - booster_h - 50))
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
	var loop_h := clampf((hi.y - lo.y) + 150.0, 420.0, avail.size.y)
	loop_rect = Rect2(Vector2(avail.position.x, avail.end.y - loop_h), Vector2(avail.size.x, loop_h))
	board_origin = loop_rect.get_center() - (lo + hi) / 2.0

	collector_rects.clear()
	var cw := minf(196.0, (s.x - 90) / 3.0)
	var ch := 145.0
	var gap := (s.x - cw * 3) / 4.0
	var cy := loop_rect.end.y + 50
	var fracs := PackedFloat32Array()
	for i in FlowModel.ACTIVE:
		var r := Rect2(Vector2(gap + i * (cw + gap), cy), Vector2(cw, ch))
		collector_rects.append(r)
		fracs.append(_frac_on_bottom(r.get_center().x))
	model.collector_frac = fracs

	# HUD
	picture_rect = Rect2(Vector2(s.x / 2 - 58, 20), Vector2(116, 116))
	lbl_level.position = Vector2(26, 18)
	lbl_lives.position = Vector2(26, 78)
	btn_restart.position = Vector2(s.x - 22 - 60, 18)
	btn_menu.position = Vector2(s.x - 22 - 60 * 2 - 8, 18)
	btn_coins.position = Vector2(s.x - 22 - 196, 92)
	btn_coins.size = Vector2(196, 56)
	lbl_status.position = Vector2(0, hud_h - 46)
	lbl_status.size = Vector2(s.x, 36)
	# Barra de boosters
	var bw := 190.0
	var bgap := (s.x - bw * 3) / 4.0
	var keys := ["undo", "magnet", "space"]
	for i in keys.size():
		var b: Button = booster_buttons[keys[i]]
		b.position = Vector2(bgap + i * (bw + bgap), s.y - booster_h + 6)
		b.size = Vector2(bw, booster_h - 26)
	lbl_hint.position = Vector2(20, s.y - booster_h - 40)
	lbl_hint.size = Vector2(s.x - 40, 30)


func content_rect() -> Rect2:
	var r := loop_rect.grow(40)
	for c in collector_rects:
		r = r.merge(c as Rect2)
	return r


func screen_rect_for_3d() -> Rect2:
	return Rect2(Vector2(8, hud_h - 6), Vector2(size.x - 16, size.y - hud_h + 6 - booster_h - 10))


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
	if model.state != "playing" or is_paused():
		return
	if not save.can_play():
		_show_no_lives()
		return
	var id := board.pick(p)
	if id < 0:
		return
	if model.is_free(id) and model.is_wrapped(id):
		board.reject(id)
		sfx.play("reject")
		_float_text("Feche mais %d caixa(s)" % int(model.tiles[id]["wrap"]), 0, Color(1, 0.8, 0.9))
		return
	if not model.is_free(id):
		tut.tip("not_free", "Esse doce está coberto. Toque nos doces de cima, os mais brilhantes.", -1, Vector2(-1, -1), 4.5)
	if not model.is_free(id) or model.occupied() >= model.capacity:
		board.reject(id)
		sfx.play("reject")
		Input.vibrate_handheld(40)
		return
	var slot := model.empty_slot_near(_frac_near(tile_center(id)))
	slot = model.tap(id, slot)
	if slot >= 0:
		board.on_tap(id, slot)
		if tut.target_tile >= 0:
			tut.clear()
			if level == 1:
				tut.tip("first_belt", "A esteira leva o doce até a caixa da mesma cor.", -1, Vector2(-1, -1), 4.0)
		sfx.play("pop", randf_range(0.92, 1.12))
		Input.vibrate_handheld(12)
		lbl_hint.visible = false
		_refresh_hud()


# ---------------------------------------------------------------- quadro

func _process(delta: float) -> void:
	if not is_paused():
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
	tip_timer += delta
	if tip_timer >= 0.5:
		tip_timer = 0.0
		_obstacle_tips()
	if model.state == "playing" and occ > 0 and occ >= model.capacity - 2 and not is_paused():
		tut.tip("belt_full", "Cuidado! Se a esteira lotar, você perde. Pegue primeiro os doces que as caixas pedem.", -1, Vector2(-1, -1), 5.5)
	if warn > 0.0 and not was_warning and model.state == "playing":
		sfx.play("warn")
	was_warning = warn > 0.0
	_refresh_hud()
	queue_redraw()


func _refresh_hud() -> void:
	if lbl_level == null:
		return
	lbl_level.text = "Nível %d" % level
	var occ := model.occupied()
	lbl_status.text = "Esteira %d/%d   ·   Caixas %d" % [occ, model.capacity, model.remaining_collectors()]
	lbl_status.add_theme_color_override("font_color", RED_SOFT if occ >= model.capacity - 1 else Color(1, 0.92, 0.97))
	var wait := save.tick_lives()
	if save.has_infinite_lives():
		lbl_lives.text = "♥ ∞"
	elif wait > 0.0:
		lbl_lives.text = "♥ %d  %d:%02d" % [save.lives, int(wait) / 60, int(wait) % 60]
	else:
		lbl_lives.text = "♥ %d" % save.lives
	btn_coins.text = "● %d  +" % save.coins
	for key in booster_buttons:
		var b: Button = booster_buttons[key]
		var n: int = save.boosters[key]
		var info: Dictionary = BOOSTER_INFO[key]
		var tail := ("×%d" % n) if n > 0 else ("● %d" % RemoteConfig.num("cost_" + key))
		b.text = "%s %s\n%s" % [info["icon"], info["name"], tail]
		b.modulate = Color.WHITE if _booster_usable(key) or model.state != "playing" else Color(1, 1, 1, 0.55)


func _level_fraction() -> float:
	var total := model.queue.size()
	if total == 0:
		return 0.0
	return float(total - model.remaining_collectors()) / total


func _draw() -> void:
	draw_rect(Rect2(0, 0, size.x, hud_h - 52), Color(0.12, 0.05, 0.17, 0.85))
	draw_rect(Rect2(0, size.y - booster_h - 4, size.x, booster_h + 4), Color(0.12, 0.05, 0.17, 0.85))
	var r := picture_rect.grow(9 + picture_pulse * 8)
	box_panel.bg_color = Color(0.16, 0.07, 0.22)
	box_panel.border_color = GOLD.lerp(Color.WHITE, picture_pulse)
	draw_style_box(box_panel, r)
	Pictures.draw(self, level, Pictures.progress(level, _level_fraction()), picture_rect)


# ---------------------------------------------------------------- HUD

func _make_ui() -> void:
	lbl_level = UiKit.label("", 46, Color(1, 0.94, 0.98), 10)
	lbl_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbl_level.autowrap_mode = TextServer.AUTOWRAP_OFF
	add_child(lbl_level)
	lbl_lives = UiKit.label("", 30, Color(1, 0.55, 0.65))
	lbl_lives.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbl_lives.autowrap_mode = TextServer.AUTOWRAP_OFF
	add_child(lbl_lives)
	lbl_status = UiKit.label("", 26, Color(1, 0.92, 0.97), 7)
	add_child(lbl_status)
	lbl_hint = UiKit.label("Toque nos doces de cima. Não deixe a esteira lotar!", 24, Color(1, 0.94, 0.98), 6)
	add_child(lbl_hint)

	btn_restart = _button("↻", PINK, Vector2(60, 60), 32)
	btn_restart.pressed.connect(_ask_restart)
	btn_menu = _button("≡", PURPLE, Vector2(60, 60), 34)
	btn_menu.pressed.connect(_show_settings)
	btn_coins = _button("", Color(0.95, 0.65, 0.15), Vector2(196, 56), 28)
	btn_coins.pressed.connect(_show_shop)
	for key in ["undo", "magnet", "space"]:
		var info: Dictionary = BOOSTER_INFO[key]
		var b := _button("", info["color"], Vector2(190, 94), 26)
		b.pressed.connect(_use_booster.bind(key))
		booster_buttons[key] = b


func _button(text: String, color: Color, min_size: Vector2, font := 28) -> Button:
	var b := UiKit.candy_button(text, color, min_size, font, sfx)
	add_child(b)
	return b


func _float_text(text: String, strength: int, color := GOLD) -> void:
	var l := UiKit.label(text, 40 + strength * 6, color.lerp(PINK, randf() * 0.3) if color == GOLD else color, 12)
	add_child(l)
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


# ---------------------------------------------------------------- modais

## Abre uma tela modal. buttons: [{"text", "color", "cb", "size"?}].
## Enquanto houver modal aberto, a esteira para.
func _show_modal(title: String, body: String, buttons: Array, extra: Control = null) -> VBoxContainer:
	_close_modal()
	var root := ColorRect.new()
	root.color = Color(0.05, 0.0, 0.08, 0.6)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	modal = root
	var panel := UiKit.panel()
	panel.custom_minimum_size = Vector2(minf(600.0, size.x - 60), 0)
	UiKit.center_panel(panel, root)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	panel.add_child(vb)
	vb.add_child(UiKit.label(title, 44, GOLD, 10))
	if body != "":
		vb.add_child(UiKit.label(body, 27, Color(1, 0.95, 0.98), 4))
	if extra != null:
		vb.add_child(extra)
	for bdef in buttons:
		var b := UiKit.candy_button(bdef["text"], bdef.get("color", GREEN), Vector2(0, bdef.get("height", 78)), bdef.get("font", 30), sfx)
		b.pressed.connect(bdef["cb"])
		vb.add_child(b)
	get_tree().process_frame.connect(func() -> void:
		if is_instance_valid(panel):
			UiKit.pop_in(panel), CONNECT_ONE_SHOT)
	return vb


func _close_modal() -> void:
	if modal != null and is_instance_valid(modal):
		modal.queue_free()
	modal = null


func _show_win() -> void:
	var body := "+%d moedas" % level_coins
	if level % Pictures.LEVELS_PER_CHAPTER == 0:
		body = "Imagem completa: %s!\n" % Pictures.image_for(level)["name"] + body
	sfx.play("coin")
	_show_modal("Nível %d concluído!" % level, body, [
		{"text": "▶  Dobrar: +%d moedas" % level_coins, "color": PURPLE, "cb": func() -> void:
			mon.show_rewarded("double_coins", func(ok: bool) -> void:
				if ok:
					save.coins += level_coins
					save.save_file()
					sfx.play("coin")
				_next_level())},
		{"text": "Continuar", "color": GREEN, "cb": _next_level},
	])


func _show_lose() -> void:
	var cost := RemoteConfig.num("continue_coin_cost")
	var buttons: Array = [
		{"text": "▶  Assistir vídeo e continuar", "color": PURPLE, "cb": func() -> void:
			mon.show_rewarded("continue", func(ok: bool) -> void:
				if ok:
					_revive()
				else:
					_show_lose())},
	]
	buttons.append({"text": "Continuar por ● %d" % cost, "color": Color(0.95, 0.65, 0.15), "cb": func() -> void:
		if save.spend(cost):
			save.save_file()
			sfx.play("coin")
			_revive()
		else:
			_show_shop()})
	var give_up_text := "Desistir" if save.has_infinite_lives() else "Desistir (−1 vida)"
	buttons.append({"text": give_up_text, "color": GRAY, "height": 64, "font": 26, "cb": _give_up})
	_show_modal("Esteira lotada!", "Continue com +2 lugares na esteira.", buttons)


func _revive() -> void:
	_close_modal()
	model.revive()
	board.belt_sparkle()
	sfx.play("magic")
	mon.log_event("revive", {"level": level})
	_refresh_hud()


func _ask_restart() -> void:
	if model.taps == 0 or model.state != "playing":
		_start(level)
		return
	var text := "Reiniciar o nível" if save.has_infinite_lives() else "Reiniciar (−1 vida)"
	_show_modal("Reiniciar?", "Você perde o progresso deste nível.", [
		{"text": text, "color": PINK, "cb": _give_up},
		{"text": "Voltar ao jogo", "color": GREEN, "cb": _close_modal},
	])


func _show_no_lives() -> void:
	var wait := save.tick_lives()
	var body := "Próxima vida em %d:%02d." % [int(wait) / 60, int(wait) % 60]
	_show_modal("Sem vidas", body, [
		{"text": "▶  Assistir vídeo: +1 vida", "color": PURPLE, "cb": func() -> void:
			mon.show_rewarded("life", func(ok: bool) -> void:
				if ok:
					save.add_life(1)
					save.save_file()
				_start(level))},
		{"text": "Vidas infinitas 2h  ·  %s" % Monetization.CATALOG["infinite_2h"]["price"], "color": PINK, "cb": func() -> void:
			mon.buy("infinite_2h", func(_ok: bool) -> void: _start(level))},
		{"text": "Esperar", "color": GRAY, "height": 64, "font": 26, "cb": _close_modal},
	])


func _confirm_buy_booster(key: String, cost: int) -> void:
	var info: Dictionary = BOOSTER_INFO[key]
	_show_modal(str(info["name"]), str(info["hint"]), [
		{"text": "Usar por ● %d" % cost, "color": Color(0.95, 0.65, 0.15), "cb": func() -> void:
			_close_modal()
			if save.spend(cost):
				save.save_file()
				sfx.play("coin")
				_apply_booster(key)},
		{"text": "▶  Grátis com vídeo", "color": PURPLE, "cb": func() -> void:
			mon.show_rewarded("booster_" + key, func(ok: bool) -> void:
				_close_modal()
				if ok:
					_apply_booster(key))},
		{"text": "Voltar", "color": GRAY, "height": 60, "font": 24, "cb": _close_modal},
	])


func _show_booster_offer(key: String) -> void:
	var info: Dictionary = BOOSTER_INFO[key]
	_show_modal(str(info["name"]), str(info["hint"]) + "\nVocê não tem moedas suficientes.", [
		{"text": "▶  Usar grátis com vídeo", "color": PURPLE, "cb": func() -> void:
			mon.show_rewarded("booster_" + key, func(ok: bool) -> void:
				_close_modal()
				if ok:
					_apply_booster(key))},
		{"text": "Loja", "color": Color(0.95, 0.65, 0.15), "cb": _show_shop},
		{"text": "Voltar", "color": GRAY, "height": 60, "font": 24, "cb": _close_modal},
	])


func _show_shop() -> void:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	var order := ["starter_pack", "remove_ads", "coins_s", "coins_m", "coins_l", "boosters", "infinite_2h"]
	for sku in order:
		var item: Dictionary = Monetization.CATALOG[sku]
		if item.get("once", false) and mon.owned(sku):
			continue
		if sku == "starter_pack" and not mon.starter_pack_active():
			continue
		if sku == "remove_ads" and save.remove_ads:
			continue
		var title := str(item["title"])
		if item.has("tag"):
			title += "  (%s)" % item["tag"]
		if sku == "starter_pack":
			title += "  · termina em " + mon.starter_pack_left()
		list.add_child(_shop_row(title, UiKit.items_text(item["items"]), str(item["price"]), func() -> void:
			mon.buy(sku, func(_ok: bool) -> void: _show_shop())))
	if free_coins_left > 0:
		list.add_child(_shop_row("Moedas grátis", "+%d moedas (%d restantes hoje)" % [FREE_COINS, free_coins_left], "▶ Vídeo", func() -> void:
			mon.show_rewarded("free_coins", func(ok: bool) -> void:
				if ok:
					free_coins_left -= 1
					save.coins += FREE_COINS
					save.save_file()
					sfx.play("coin")
				_show_shop())))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, minf(size.y * 0.55, 760.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_show_modal("Loja", "Você tem ● %d" % save.coins, [
		{"text": "Fechar", "color": GRAY, "height": 64, "font": 26, "cb": _close_modal},
	], scroll)


func _shop_row(title: String, desc: String, price: String, cb: Callable) -> Control:
	var row := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.36, 0.16, 0.44)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(14)
	row.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	row.add_child(hb)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)
	var t := UiKit.label(title, 26, GOLD, 5)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	vb.add_child(t)
	var d := UiKit.label(desc, 20, Color(1, 0.9, 0.97), 3)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	vb.add_child(d)
	var b := UiKit.candy_button(price, GREEN, Vector2(150, 64), 24, sfx)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	hb.add_child(b)
	return row


func _show_daily() -> void:
	var days: Array = RemoteConfig.value("daily")
	var today := save.daily_index()
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for i in days.size():
		var cellp := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(16)
		sb.set_content_margin_all(8)
		sb.bg_color = Color(0.95, 0.65, 0.15) if i == today else (Color(0.3, 0.6, 0.35) if i < today else Color(0.36, 0.16, 0.44))
		cellp.add_theme_stylebox_override("panel", sb)
		cellp.custom_minimum_size = Vector2(122, 104)
		var l := UiKit.label("Dia %d\n%s" % [i + 1, _short_reward(days[i])], 19, Color.WHITE, 4)
		cellp.add_child(l)
		grid.add_child(cellp)
	var cc := CenterContainer.new()
	cc.add_child(grid)
	_show_modal("Presente do dia", "Volte todo dia para ganhar mais!", [
		{"text": "Pegar", "color": GREEN, "cb": func() -> void:
			var r := save.claim_daily()
			save.save_file()
			sfx.play("coin")
			_close_modal()
			_float_text("+" + UiKit.items_text(r), 1)
			_refresh_hud()},
	], cc)


func _short_reward(r: Dictionary) -> String:
	var parts: Array = ["● %d" % int(r.get("coins", 0))]
	for k in ["undo", "magnet", "space"]:
		if r.has(k):
			parts.append("%s×%d" % [BOOSTER_INFO[k]["icon"], int(r[k])])
	return "\n".join(parts)


func _show_settings() -> void:
	var on_off := func(v: bool) -> String: return "ligado" if v else "desligado"
	var buttons: Array = [
		{"text": "Som: " + on_off.call(sfx.sound_on), "color": Color(0.2, 0.7, 0.85), "cb": func() -> void:
			sfx.sound_on = not sfx.sound_on
			save.sound = sfx.sound_on
			save.save_file()
			_show_settings()},
		{"text": "Música: " + on_off.call(sfx.music_on), "color": PURPLE, "cb": func() -> void:
			sfx.set_music(not sfx.music_on)
			save.music = sfx.music_on
			save.save_file()
			_show_settings()},
	]
	if notifier.available():
		var notif_active := save.notif_on and notifier.has_permission()
		buttons.append({"text": "Avisos: " + ("ligados" if notif_active else "desligados"), "color": PINK, "cb": func() -> void:
			if notif_active:
				save.notif_on = false
				save.save_file()
				notifier.cancel_all()
			elif notifier.has_permission():
				save.notif_on = true
				save.save_file()
			elif save.notif_asked:
				# Já negado antes: o Android só deixa ligar pelas configurações do app.
				notifier.open_app_settings()
				save.notif_on = true
				save.save_file()
			else:
				save.notif_asked = true
				save.save_file()
				notifier.request_permission()
			_show_settings()})
	buttons.append({"text": "Fechar", "color": GRAY, "height": 64, "font": 26, "cb": _close_modal})
	_show_modal("Configurações", "", buttons)


## Ofertas únicas em momentos de bom humor (início de nível, não após derrota).
func _maybe_offer() -> void:
	if modal != null:
		return
	if mon.starter_pack_should_open(level):
		save.starter_seen_at = SaveData.now()
		save.save_file()
		var item: Dictionary = Monetization.CATALOG["starter_pack"]
		_show_modal("Pacote inicial", UiKit.items_text(item["items"]) + "\nOferta única por %dh!" % RemoteConfig.num("starter_pack_hours"), [
			{"text": "Comprar  ·  %s" % item["price"], "color": GREEN, "cb": func() -> void:
				mon.buy("starter_pack", func(_ok: bool) -> void: _close_modal())},
			{"text": "Agora não", "color": GRAY, "height": 60, "font": 24, "cb": _close_modal},
		])
		return
	if level >= RemoteConfig.num("remove_ads_offer_level") and not save.remove_ads and not save.offers_seen.has("remove_ads"):
		save.offers_seen.append("remove_ads")
		save.save_file()
		var item2: Dictionary = Monetization.CATALOG["remove_ads"]
		_show_modal("Jogue sem anúncios", "Remove os anúncios entre níveis para sempre. Os vídeos com recompensa continuam opcionais.", [
			{"text": "Comprar  ·  %s" % item2["price"], "color": GREEN, "cb": func() -> void:
				mon.buy("remove_ads", func(_ok: bool) -> void: _close_modal())},
			{"text": "Agora não", "color": GRAY, "height": 60, "font": 24, "cb": _close_modal},
		])
