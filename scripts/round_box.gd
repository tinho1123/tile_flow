class_name RoundBox
extends RefCounted
## Malha de caixa com cantos e bordas arredondados (corpo dos doces, bandeja e caixas).
## chanfro arredondado em cima e embaixo. Três superfícies:
##   0 = base colorida, 1 = corpo marfim, 2 = face de cima (com UV para a textura)

const SURF_BACK := 0
const SURF_BODY := 1
const SURF_FACE := 2


static func build(w: float, d: float, h: float, corner: float, top_bevel: float,
		bottom_bevel: float, split: float, segs := 6, steps := 4) -> ArrayMesh:
	var hx := w / 2.0
	var hz := d / 2.0
	# Perfil vertical: [recuo, altura, normal_horizontal, normal_vertical]
	var profile_back: Array = []
	var profile_body: Array = []
	for k in steps + 1:
		var t := PI / 2.0 * k / steps
		profile_back.append([bottom_bevel - bottom_bevel * sin(t), bottom_bevel - bottom_bevel * cos(t), sin(t), -cos(t)])
	profile_back.append([0.0, split, 1.0, 0.0])
	profile_body.append([0.0, split, 1.0, 0.0])
	profile_body.append([0.0, h - top_bevel, 1.0, 0.0])
	for k in range(1, steps + 2):
		var t := PI / 2.0 * k / (steps + 1)
		profile_body.append([top_bevel - top_bevel * cos(t), h - top_bevel + top_bevel * sin(t), cos(t), sin(t)])

	var mesh := ArrayMesh.new()
	_add_band(mesh, profile_back, hx, hz, corner, segs, true)
	_add_band(mesh, profile_body, hx, hz, corner, segs, false)
	_add_top(mesh, hx, hz, corner, top_bevel, h, segs)
	return mesh


## Pontos do contorno (sentido anti-horário visto de cima) com normal 2D.
static func _ring(hx: float, hz: float, r: float, inset: float, segs: int) -> Array:
	var pts: Array = []
	var ex := hx - inset
	var ez := hz - inset
	var ri: float = max(r - inset, 0.005)
	var centers := [Vector2(ex - ri, ez - ri), Vector2(-(ex - ri), ez - ri),
		Vector2(-(ex - ri), -(ez - ri)), Vector2(ex - ri, -(ez - ri))]
	for c in 4:
		for s in segs + 1:
			var a := PI / 2.0 * (c + float(s) / segs)
			var n := Vector2(cos(a), sin(a))
			pts.append([centers[c] + n * ri, n])
	return pts


static func _add_band(mesh: ArrayMesh, profile: Array, hx: float, hz: float, r: float,
		segs: int, with_bottom: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for p in profile:
		rings.append(_ring(hx, hz, r, p[0], segs))
	var count: int = rings[0].size()
	for k in profile.size() - 1:
		var p0: Array = profile[k]
		var p1: Array = profile[k + 1]
		for i in count:
			var j := (i + 1) % count
			var a0: Array = rings[k][i]
			var b0: Array = rings[k][j]
			var a1: Array = rings[k + 1][i]
			var b1: Array = rings[k + 1][j]
			var v := [
				[a0, p0], [b0, p0], [b1, p1],
				[a0, p0], [b1, p1], [a1, p1],
			]
			for e in v:
				var pt: Array = e[0]
				var pr: Array = e[1]
				var n2: Vector2 = pt[1]
				st.set_normal(Vector3(n2.x * pr[2], pr[3], n2.y * pr[2]).normalized())
				st.add_vertex(Vector3(pt[0].x, pr[1], pt[0].y))
	if with_bottom:
		var base: Array = rings[0]
		var y: float = profile[0][1]
		for i in count:
			var j := (i + 1) % count
			for pt in [[Vector2.ZERO], base[j], base[i]]:
				st.set_normal(Vector3.DOWN)
				st.add_vertex(Vector3(pt[0].x, y, pt[0].y))
	st.commit(mesh)


static func _add_top(mesh: ArrayMesh, hx: float, hz: float, r: float, bevel: float,
		h: float, segs: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := _ring(hx, hz, r, bevel, segs)
	var ex := hx - bevel
	var ez := hz - bevel
	var count := ring.size()
	for i in count:
		var j := (i + 1) % count
		for p in [Vector2.ZERO, ring[i][0], ring[j][0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2((p.x + ex) / (2.0 * ex), (p.y + ez) / (2.0 * ez)))
			st.add_vertex(Vector3(p.x, h, p.y))
	st.commit(mesh)
