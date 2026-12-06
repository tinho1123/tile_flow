class_name CandyPainter
extends RefCounted
## Desenha os doces por código. Cada tipo tem uma cor e um formato próprio,
## para que dê para distinguir mesmo sem perceber bem as cores.

const COUNT := 10

const COLORS := [
	Color(0.93, 0.26, 0.3),   # 0 morango
	Color(0.2, 0.55, 0.95),   # 1 mirtilo
	Color(0.3, 0.78, 0.36),   # 2 menta
	Color(1.0, 0.8, 0.15),    # 3 limão
	Color(0.62, 0.35, 0.9),   # 4 uva
	Color(1.0, 0.55, 0.15),   # 5 laranja
	Color(1.0, 0.45, 0.72),   # 6 chiclete
	Color(0.2, 0.82, 0.85),   # 7 hortelã-azul
	Color(0.55, 0.33, 0.2),   # 8 chocolate
	Color(0.7, 0.88, 0.2),    # 9 maçã verde
]

const NAMES := ["morango", "mirtilo", "menta", "limão", "uva", "laranja", "chiclete", "hortelã", "chocolate", "maçã"]


static func color(kind: int) -> Color:
	return COLORS[kind % COUNT]


## Peça completa: base colorida com borda, brilho e o símbolo do formato.
static func paint(ci: CanvasItem, kind: int, r: Rect2, dim := false) -> void:
	var c := color(kind)
	if dim:
		c = c.lerp(Color(0.25, 0.3, 0.28), 0.55)
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(int(r.size.x * 0.28))
	box.anti_aliasing = true
	# Borda inferior (volume).
	box.bg_color = c.darkened(0.35)
	ci.draw_style_box(box, Rect2(r.position + Vector2(0, r.size.y * 0.07), r.size))
	box.bg_color = c
	ci.draw_style_box(box, r)
	# Brilho.
	var gloss := Rect2(r.position + r.size * Vector2(0.14, 0.08), r.size * Vector2(0.72, 0.3))
	box.bg_color = Color(1, 1, 1, 0.12 if dim else 0.28)
	box.set_corner_radius_all(int(r.size.x * 0.16))
	ci.draw_style_box(box, gloss)
	symbol(ci, kind, r.get_center() + Vector2(0, r.size.y * 0.04), r.size.x * 0.27, Color(1, 1, 1, 0.55 if dim else 0.95))


## Só o formato, centrado em `c` com raio `s`.
static func symbol(ci: CanvasItem, kind: int, c: Vector2, s: float, col: Color) -> void:
	match kind % COUNT:
		0:
			ci.draw_circle(c, s, col)
		1:
			ci.draw_rect(Rect2(c - Vector2(s, s) * 0.85, Vector2(s, s) * 1.7), col)
		2:
			ci.draw_colored_polygon(_ngon(c, s * 1.15, 3, -PI / 2), col)
		3:
			ci.draw_colored_polygon(_star(c, s * 1.15, s * 0.5), col)
		4:
			ci.draw_colored_polygon(_ngon(c, s * 1.1, 4, -PI / 2), col)
		5:
			ci.draw_colored_polygon(_ngon(c, s * 1.0, 6, 0), col)
		6:
			_heart(ci, c, s, col)
		7:
			ci.draw_arc(c, s * 0.75, 0, TAU, 32, col, s * 0.42, true)
		8:
			ci.draw_rect(Rect2(c - Vector2(s * 1.1, s * 0.45), Vector2(s * 2.2, s * 0.9)), col)
		9:
			ci.draw_colored_polygon(_ngon(c, s * 1.05, 5, -PI / 2), col)


static func _ngon(c: Vector2, r: float, n: int, start: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := start + TAU * i / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


static func _star(c: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + TAU * i / 10.0
		var r := r_out if i % 2 == 0 else r_in
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


static func _heart(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var rr := s * 0.52
	ci.draw_circle(c + Vector2(-rr * 0.9, -rr * 0.35), rr, col)
	ci.draw_circle(c + Vector2(rr * 0.9, -rr * 0.35), rr, col)
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-s * 0.98, -rr * 0.1),
		c + Vector2(s * 0.98, -rr * 0.1),
		c + Vector2(0, s * 1.05),
	]), col)
