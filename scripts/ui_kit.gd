class_name UiKit
extends RefCounted
## Peças de interface no estilo doce: botões com "relevo", painéis e textos.

const GOLD := Color(1.0, 0.82, 0.35)
const PANEL_BG := Color(0.26, 0.1, 0.33, 0.97)


static func candy_button(text: String, color: Color, min_size: Vector2, font := 28, sfx: Sfx = null) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(k, Color.WHITE)
	b.add_theme_color_override("font_outline_color", color.darkened(0.5))
	b.add_theme_constant_override("outline_size", 6)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color
		if state == "hover":
			sb.bg_color = color.lightened(0.1)
		elif state == "pressed":
			sb.bg_color = color.darkened(0.15)
		elif state == "disabled":
			sb.bg_color = color.lerp(Color(0.4, 0.4, 0.45), 0.6)
		sb.set_corner_radius_all(22)
		sb.border_width_bottom = 2 if state == "pressed" else 6
		sb.border_color = color.darkened(0.35)
		sb.set_content_margin_all(10)
		sb.anti_aliasing = true
		b.add_theme_stylebox_override(state, sb)
	if sfx != null:
		b.pressed.connect(func() -> void: sfx.play("pop", 1.2))
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size / 2.0
		b.scale = Vector2(0.94, 0.94))
	b.button_up.connect(func() -> void: b.scale = Vector2.ONE)
	return b


static func panel() -> PanelContainer:
	var p := PanelContainer.new()
	var ps := StyleBoxFlat.new()
	ps.bg_color = PANEL_BG
	ps.border_color = GOLD
	ps.set_border_width_all(5)
	ps.set_corner_radius_all(30)
	ps.set_content_margin_all(30)
	ps.shadow_color = Color(0, 0, 0, 0.45)
	ps.shadow_size = 18
	p.add_theme_stylebox_override("panel", ps)
	p.custom_minimum_size = Vector2(560, 0)
	return p


## Coloca o painel centralizado dentro de `root` (que ocupa a tela).
static func center_panel(p: Control, root: Control) -> void:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cc)
	cc.add_child(p)


static func label(t: String, sz: int, col := Color(1, 0.94, 0.98), outline := 8) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.25, 0.05, 0.25))
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func pop_in(c: Control) -> void:
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2(0.6, 0.6)
	c.modulate.a = 0.0
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, 0.18)


## Texto curto de itens: "500 moedas · 3 desfazer · ..."
static func items_text(items: Dictionary) -> String:
	var parts: Array = []
	if items.has("coins"):
		parts.append("%d moedas" % int(items["coins"]))
	if items.has("undo"):
		parts.append("%d Desfazer" % int(items["undo"]))
	if items.has("magnet"):
		parts.append("%d Ímã" % int(items["magnet"]))
	if items.has("space"):
		parts.append("%d Espaço extra" % int(items["space"]))
	if items.has("lives"):
		parts.append("%d vida(s)" % int(items["lives"]))
	if items.has("infinite_h"):
		parts.append("vidas infinitas %dh" % int(items["infinite_h"]))
	if items.get("remove_ads", false):
		parts.append("sem anúncios")
	return " · ".join(parts)
