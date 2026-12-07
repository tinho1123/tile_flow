class_name CandyPainter
extends RefCounted
## Cores e formatos dos doces. Cada tipo tem uma cor e um símbolo próprio,
## para que dê para distinguir mesmo sem perceber bem as cores. Os símbolos
## são polígonos em escala unitária (raio ~1), usados no 2D e extrudados no 3D.

const COUNT := 10

const COLORS := [
	Color(1.0, 0.24, 0.32),   # 0 morango — círculo
	Color(0.18, 0.56, 1.0),   # 1 mirtilo — quadrado
	Color(0.25, 0.85, 0.4),   # 2 menta — triângulo
	Color(1.0, 0.82, 0.1),    # 3 limão — estrela
	Color(0.66, 0.36, 1.0),   # 4 uva — losango
	Color(1.0, 0.52, 0.1),    # 5 laranja — hexágono
	Color(1.0, 0.42, 0.75),   # 6 chiclete — coração
	Color(0.12, 0.86, 0.88),  # 7 hortelã — cruz
	Color(0.6, 0.36, 0.22),   # 8 chocolate — barra
	Color(0.68, 0.92, 0.16),  # 9 maçã verde — pentágono
]


static func color(kind: int) -> Color:
	if kind >= 100:
		return Color(1.0, 0.95, 1.0)  # arco-íris
	return COLORS[kind % COUNT]


static func polygon(kind: int) -> PackedVector2Array:
	if kind >= 100:
		return _star(1.25, 0.55)
	match kind % COUNT:
		0: return _ngon(1.0, 28, 0.0)
		1: return _ngon(1.1, 4, PI / 4)
		2: return _ngon(1.2, 3, -PI / 2, Vector2(0, 0.18))
		3: return _star(1.2, 0.52)
		4: return PackedVector2Array([Vector2(0, -1.2), Vector2(0.85, 0), Vector2(0, 1.2), Vector2(-0.85, 0)])
		5: return _ngon(1.05, 6, 0.0)
		6: return _heart()
		7: return _plus(1.05, 0.38)
		8: return PackedVector2Array([Vector2(-1.15, -0.45), Vector2(1.15, -0.45), Vector2(1.15, 0.45), Vector2(-1.15, 0.45)])
		_: return _ngon(1.1, 5, -PI / 2, Vector2(0, 0.08))


## Desenho 2D de um doce (usado em telas planas).
static func paint(ci: CanvasItem, kind: int, r: Rect2) -> void:
	var c := color(kind)
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(int(r.size.x * 0.28))
	box.anti_aliasing = true
	box.bg_color = c.darkened(0.35)
	ci.draw_style_box(box, Rect2(r.position + Vector2(0, r.size.y * 0.07), r.size))
	box.bg_color = c
	ci.draw_style_box(box, r)
	var pts := polygon(kind)
	var s := r.size.x * 0.27
	var center := r.get_center()
	for i in pts.size():
		pts[i] = center + pts[i] * s
	ci.draw_colored_polygon(pts, Color(1, 1, 1, 0.95))


static func _ngon(r: float, n: int, start: float, off := Vector2.ZERO) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := start + TAU * i / n
		pts.append(off + Vector2(cos(a), sin(a)) * r)
	return pts


static func _star(r_out: float, r_in: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + TAU * i / 10.0
		pts.append(Vector2(cos(a), sin(a)) * (r_out if i % 2 == 0 else r_in))
	return pts


static func _heart() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 40:
		var t := TAU * i / 40.0
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)
		pts.append(Vector2(x, -y) / 15.0 + Vector2(0, 0.1))
	return pts


static func _plus(r: float, w: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-w, -r), Vector2(w, -r), Vector2(w, -w), Vector2(r, -w),
		Vector2(r, w), Vector2(w, w), Vector2(w, r), Vector2(-w, r),
		Vector2(-w, w), Vector2(-r, w), Vector2(-r, -w), Vector2(-w, -w),
	])
