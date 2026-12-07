class_name Tutorial
extends Control
## Tutorial guiado: um anel pulsante com uma "mão" aponta onde tocar e um
## balão explica o passo. Cada dica aparece uma única vez (fica salva).
##
## Dicas:
## - first_tap      (nível 1) toque neste doce
## - first_belt     (nível 1) a esteira leva à caixa da mesma cor
## - first_close    (nível 1) 3 iguais fecham a caixa e pintam a imagem
## - belt_full      (quando a esteira chega perto de lotar pela 1ª vez)
## - not_free       (1º toque num doce coberto)
## - booster        (nível 3) apresenta o Ímã, com um de presente
## - wrapped        (1º nível com doce embrulhado)
## - rainbow        (1º nível com doce arco-íris)

var main: Control
var save: SaveData
var target_tile := -1          ## doce apontado (ou -1)
var target_point := Vector2.ZERO
var has_point := false
var _bubble: PanelContainer
var _bubble_text: Label
var _time := 0.0
var _hide_at := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 0.97, 0.99)
	sb.border_color = Color(1.0, 0.42, 0.72)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(24)
	sb.set_content_margin_all(18)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	_bubble.add_theme_stylebox_override("panel", sb)
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_text = Label.new()
	_bubble_text.add_theme_font_size_override("font_size", 27)
	_bubble_text.add_theme_color_override("font_color", Color(0.3, 0.08, 0.3))
	_bubble_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble.add_child(_bubble_text)
	_bubble.visible = false
	add_child(_bubble)


func seen(key: String) -> bool:
	return save.offers_seen.has("tip:" + key)


func _mark(key: String) -> void:
	if not seen(key):
		save.offers_seen.append("tip:" + key)
		save.save_file()


## Mostra uma dica (uma vez). `tile` = doce a apontar; `point` = ponto da tela.
func tip(key: String, text: String, tile := -1, point := Vector2(-1, -1), seconds := 0.0) -> bool:
	if seen(key) or main.is_paused():
		return false
	_mark(key)
	show_text(text, seconds)
	target_tile = tile
	has_point = point.x >= 0.0
	target_point = point
	return true


func show_text(text: String, seconds := 0.0) -> void:
	var screen: Vector2 = main.size
	var w := minf(560.0, screen.x - 60.0)
	_bubble_text.text = text
	_bubble_text.custom_minimum_size = Vector2(w - 36.0, 0)
	_bubble.visible = true
	_bubble.custom_minimum_size = Vector2(w, 0)
	_bubble.reset_size()
	_bubble.position = Vector2((screen.x - w) / 2.0, screen.y * 0.2)
	_bubble.pivot_offset = _bubble.size / 2.0
	_bubble.scale = Vector2(0.7, 0.7)
	create_tween().tween_property(_bubble, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hide_at = _time + seconds if seconds > 0.0 else 0.0


func clear() -> void:
	_bubble.visible = false
	target_tile = -1
	has_point = false
	_hide_at = 0.0


func active() -> bool:
	return _bubble.visible


func _process(delta: float) -> void:
	_time += delta
	if _hide_at > 0.0 and _time >= _hide_at:
		clear()
	queue_redraw()


func _draw() -> void:
	var p := Vector2.ZERO
	var ok := false
	if target_tile >= 0 and main.board._tile_nodes.has(target_tile):
		var b: Board3D = main.board
		p = b.camera.unproject_position(b.tile_position(target_tile) + Vector3(0, b._tile_h, 0))
		ok = true
	elif has_point:
		p = target_point
		ok = true
	if not ok:
		return
	var pulse := 0.5 + 0.5 * sin(_time * 6.0)
	draw_arc(p, 46.0 + pulse * 12.0, 0, TAU, 40, Color(1, 1, 1, 0.9 - pulse * 0.5), 6.0, true)
	draw_arc(p, 30.0, 0, TAU, 40, Color(1, 0.42, 0.72, 0.9), 5.0, true)
	# "Mão": um dedo estilizado tocando, que sobe e desce.
	var tip_pos := p + Vector2(18, 22) + Vector2(0, -pulse * 14.0)
	var finger := PackedVector2Array([
		tip_pos, tip_pos + Vector2(26, 6), tip_pos + Vector2(64, 70), tip_pos + Vector2(70, 110),
		tip_pos + Vector2(20, 128), tip_pos + Vector2(-6, 92), tip_pos + Vector2(-2, 12),
	])
	var outline := finger.duplicate()
	outline.append(finger[0])
	draw_colored_polygon(finger, Color(1, 0.93, 0.85))
	draw_polyline(outline, Color(0.35, 0.12, 0.3), 5.0, true)
	draw_circle(tip_pos + Vector2(10, 6), 12.0, Color(1, 0.93, 0.85))
