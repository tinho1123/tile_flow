class_name Board3D
extends Node3D
## Tudo o que é 3D: doces, esteira, bandeja, caixas, partículas, luz e câmera.
## As posições vêm do layout 2D da tela principal (em pixels do plano), que
## é convertido para o mundo 3D por `to3`.

const S := 0.01                ## metros por pixel do plano
const BELT_Y := 0.14           ## altura do topo da esteira
const FLY_TIME := 0.32
const DROP_TIME := 0.34
const DONE_PAUSE := 0.45

var host: Control              ## main.gd (layout, modelo, sons)
var model: FlowModel

var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()

var _body_mesh: ArrayMesh
var _symbol_meshes := {}
var _mat_body := {}            ## kind -> material
var _mat_dim := {}
var _mat_symbol := {}
var _tile_nodes := {}          ## id -> Node3D
var _tile_h := 0.36
var _tile_w := 0.8
var _belt_nodes: Array = []    ## Node3D por posição da esteira
var _belt_kind: PackedInt32Array = PackedInt32Array()
var _arriving := {}            ## slot -> {"node", "from", "t"}
var _flyers: Array = []        ## {"node", "from", "to", "t", "c"}
var _stripes := MultiMeshInstance3D.new()
var _belt_root := Node3D.new()
var _rail_mat := StandardMaterial3D.new()
var _tray := MeshInstance3D.new()
var _collectors: Array = []    ## estado visual de cada caixa
var _floor := MeshInstance3D.new()
var _time := 0.0
var _shake := 0.0
var _cam_base := Transform3D()


func _ready() -> void:
	_make_environment()
	add_child(_belt_root)
	_stripes.multimesh = MultiMesh.new()
	_stripes.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var stripe := BoxMesh.new()
	stripe.size = Vector3(0.04, 0.012, 0.5)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.32, 0.22, 0.4)
	sm.roughness = 0.6
	stripe.material = sm
	_stripes.multimesh.mesh = stripe
	_stripes.multimesh.instance_count = 72
	_stripes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stripes)
	add_child(_tray)


func to3(p: Vector2, y := 0.0) -> Vector3:
	var c: Vector2 = host.size / 2.0
	return Vector3((p.x - c.x) * S, y, (p.y - c.y) * S)


# ---------------------------------------------------------------- cena

func _make_environment() -> void:
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.1, 0.27)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.9, 0.98)
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun.light_energy = 1.05
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.rotation_degrees = Vector3(-62, 28, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)

	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.55, 0.85)
	fill.light_energy = 0.35
	fill.omni_range = 14.0
	fill.position = Vector3(-4, 3, -5)
	add_child(fill)

	camera.fov = 38.0
	add_child(camera)
	camera.current = true

	# Chão: degradê radial com bolinhas, em shader.
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded;
uniform vec3 inner : source_color = vec3(0.42, 0.2, 0.52);
uniform vec3 outer : source_color = vec3(0.13, 0.06, 0.2);
uniform vec3 dot_col : source_color = vec3(0.55, 0.3, 0.65);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = length(wpos.xz) / 9.0;
	vec3 c = mix(inner, outer, clamp(d, 0.0, 1.0));
	vec2 g = wpos.xz * 2.2;
	vec2 cell = fract(g) - 0.5;
	float row = mod(floor(g.y), 2.0);
	cell = fract(g + vec2(row * 0.5, 0.0)) - 0.5;
	float dotm = 1.0 - smoothstep(0.1, 0.13, length(cell));
	c = mix(c, dot_col, dotm * 0.35 * (1.0 - clamp(d, 0.0, 1.0)));
	ALBEDO = c;
}
"""
	var fm := ShaderMaterial.new()
	fm.shader = sh
	plane.material = fm
	_floor.mesh = plane
	_floor.position.y = -0.02
	_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_floor)


var _rainbow_mat: ShaderMaterial
var _wrap_mat: StandardMaterial3D


func _rainbow_material() -> ShaderMaterial:
	if _rainbow_mat != null:
		return _rainbow_mat
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform float dim = 0.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
vec3 hue(float h) {
	vec3 k = vec3(1.0, 2.0 / 3.0, 1.0 / 3.0);
	return clamp(abs(fract(vec3(h) + k) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}
void fragment() {
	vec3 c = hue(wpos.x * 1.6 + wpos.z * 1.1 + TIME * 0.35);
	ALBEDO = mix(c * 0.9 + 0.1, vec3(0.4), dim);
	ROUGHNESS = 0.15;
	SPECULAR = 0.8;
	EMISSION = c * 0.35 * (1.0 - dim);
}
"""
	_rainbow_mat = ShaderMaterial.new()
	_rainbow_mat.shader = sh
	return _rainbow_mat


func _candy_material(kind: int, dim: bool) -> Material:
	if kind == LevelGen.RAINBOW and not dim:
		return _rainbow_material()
	var cache := _mat_dim if dim else _mat_body
	if cache.has(kind):
		return cache[kind]
	var m := StandardMaterial3D.new()
	var c := CandyPainter.color(kind)
	if dim:
		c = c.lerp(Color(0.32, 0.26, 0.38), 0.55)
	m.albedo_color = c
	m.roughness = 0.16 if not dim else 0.5
	m.metallic_specular = 0.8
	m.rim_enabled = true
	m.rim = 0.2
	m.rim_tint = 0.5
	cache[kind] = m
	return m


func _symbol_material(kind: int) -> StandardMaterial3D:
	if _mat_symbol.has(kind):
		return _mat_symbol[kind]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 0.98, 0.97).lerp(CandyPainter.color(kind), 0.08)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_symbol[kind] = m
	return m


## Polígono extrudado (símbolo em relevo no topo do doce).
func _symbol_mesh(kind: int) -> ArrayMesh:
	if _symbol_meshes.has(kind):
		return _symbol_meshes[kind]
	var poly := CandyPainter.polygon(kind)
	var depth := 0.12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := Geometry2D.triangulate_polygon(poly)
	for i in range(0, tris.size(), 3):
		for k in [0, 2, 1]:
			var p := poly[tris[i + k]]
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x, depth, p.y))
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var e := (b - a).normalized()
		var nrm := Vector3(e.y, 0.0, -e.x)
		if Geometry2D.is_polygon_clockwise(poly):
			nrm = -nrm
		var quad := [Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(b.x, depth, b.y),
			Vector3(a.x, 0, a.y), Vector3(b.x, depth, b.y), Vector3(a.x, depth, a.y)]
		for v in quad:
			st.set_normal(nrm)
			st.add_vertex(v)
	var mesh := st.commit()
	_symbol_meshes[kind] = mesh
	return mesh


## Nó de um doce: corpo arredondado + símbolo em relevo. Origem na base.
func make_candy(kind: int, w: float) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _body_mesh
	body.scale = Vector3.ONE * (w / _tile_w)
	body.material_override = _candy_material(kind, false)
	root.add_child(body)
	var sym := MeshInstance3D.new()
	sym.name = "Symbol"
	sym.mesh = _symbol_mesh(kind)
	sym.material_override = _symbol_material(kind)
	var ss := w * 0.3
	sym.scale = Vector3(ss, ss, ss)
	sym.position.y = _tile_h * (w / _tile_w) - 0.005
	sym.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sym)
	return root


func set_candy_dim(node: Node3D, kind: int, dim: bool) -> void:
	(node.get_node("Body") as MeshInstance3D).material_override = _candy_material(kind, dim)
	(node.get_node("Symbol") as MeshInstance3D).visible = true
	(node.get_node("Symbol") as MeshInstance3D).transparency = 0.45 if dim else 0.0


# ---------------------------------------------------------------- nível

func build_level() -> void:
	for n in _tile_nodes.values():
		(n as Node).queue_free()
	_tile_nodes.clear()
	for n in _belt_nodes:
		if n != null:
			(n as Node).queue_free()
	for f in _flyers:
		(f["node"] as Node).queue_free()
	_flyers.clear()
	for a in _arriving.values():
		(a["node"] as Node).queue_free()
	_arriving.clear()
	for c in _collectors:
		(c["root"] as Node).queue_free()
	_collectors.clear()

	var cell: Vector2 = host.cell
	_tile_w = cell.x * S * 0.9
	_tile_h = _tile_w * 0.42
	_body_mesh = RoundBox.build(_tile_w, _tile_w, _tile_h, _tile_w * 0.3, _tile_w * 0.14, _tile_w * 0.06, _tile_h * 0.2, 6, 4)

	_build_tray()
	_build_belt()
	_build_collectors()

	# Doces do tabuleiro, caindo do alto em cascata.
	var order := []
	for i in model.tiles.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return int(model.tiles[a]["layer"]) < int(model.tiles[b]["layer"]) or (int(model.tiles[a]["layer"]) == int(model.tiles[b]["layer"]) and (model.tiles[a]["pos"] as Vector2).y < (model.tiles[b]["pos"] as Vector2).y))
	var k := 0
	for id in order:
		var t: Dictionary = model.tiles[id]
		var node := make_candy(int(t["kind"]), _tile_w)
		add_child(node)
		var target := tile_position(id)
		node.position = target + Vector3(0, 4.0, 0)
		node.scale = Vector3.ONE * 0.6
		var tw := create_tween().set_parallel(true)
		var delay := k * 0.012
		tw.tween_property(node, "position", target, 0.45).set_delay(delay).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(node, "scale", Vector3.ONE, 0.3).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tile_nodes[id] = node
		if int(t.get("wrap", 0)) > 0:
			_add_wrapper(node, int(t["wrap"]))
		k += 1
	refresh_dim()
	fit_camera()


## Embrulho translúcido com laço e o número de caixas que faltam.
func _add_wrapper(node: Node3D, left: int) -> void:
	if _wrap_mat == null:
		_wrap_mat = StandardMaterial3D.new()
		_wrap_mat.albedo_color = Color(1.0, 0.92, 0.97, 0.62)
		_wrap_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_wrap_mat.roughness = 0.1
		_wrap_mat.metallic_specular = 1.0
		_wrap_mat.rim_enabled = true
		_wrap_mat.rim = 0.8
	var wrap := Node3D.new()
	wrap.name = "Wrap"
	node.add_child(wrap)
	var shell := MeshInstance3D.new()
	var w := _tile_w * 1.1
	shell.mesh = RoundBox.build(w, w, _tile_h * 1.25, w * 0.32, w * 0.16, w * 0.06, _tile_h * 0.2, 6, 4)
	shell.material_override = _wrap_mat
	shell.position.y = -_tile_h * 0.05
	wrap.add_child(shell)
	var ribbon := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(_tile_w * 1.14, _tile_h * 1.3, _tile_w * 0.16)
	ribbon.mesh = rb
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(1.0, 0.3, 0.55)
	rm.roughness = 0.3
	ribbon.material_override = rm
	ribbon.position.y = _tile_h * 0.6
	wrap.add_child(ribbon)
	var label := Label3D.new()
	label.name = "Count"
	label.text = str(left)
	label.font_size = 96
	label.outline_size = 22
	label.modulate = Color(1, 1, 1)
	label.outline_modulate = Color(0.75, 0.1, 0.4)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.005 * (_tile_w / 0.8)
	label.position.y = _tile_h * 1.6
	wrap.add_child(label)


func on_wrap_changed(id: int, left: int) -> void:
	var node: Node3D = _tile_nodes.get(id)
	if node == null or not node.has_node("Wrap"):
		return
	var wrap: Node3D = node.get_node("Wrap")
	if left > 0:
		(wrap.get_node("Count") as Label3D).text = str(left)
		var tw := create_tween()
		tw.tween_property(wrap, "scale", Vector3.ONE * 1.15, 0.08)
		tw.tween_property(wrap, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK)
		return
	wrap.name = "WrapGone"
	var tw2 := create_tween().set_parallel(true)
	tw2.tween_property(wrap, "scale", Vector3.ONE * 1.6, 0.25)
	tw2.tween_property(wrap, "position:y", 0.4, 0.25)
	tw2.chain().tween_callback(wrap.queue_free)
	burst(node.global_position + Vector3(0, _tile_h, 0), Color(1.0, 0.5, 0.75), 18, 2.2)


func on_rainbow_used(slot: int, c: int, pulled: Array) -> void:
	var node: Node3D = _belt_nodes[slot]
	_belt_nodes[slot] = null
	_belt_kind[slot] = -1
	if _arriving.has(slot):
		node = _arriving[slot]["node"]
		_arriving.erase(slot)
	if node != null:
		var r: Rect2 = host.collector_rects[c]
		_flyers.append({"node": node, "from": node.position, "to": to3(r.get_center(), 0.5), "t": 0.0, "c": c, "kind": LevelGen.RAINBOW, "vanish": true})
	for s in pulled:
		on_absorbed(s, c, model.collector_kind[c] if model.collector_kind[c] >= 0 else 0)


func tile_position(id: int) -> Vector3:
	var t: Dictionary = model.tiles[id]
	var c: Vector2 = host.tile_center(id)
	return to3(c, 0.06 + int(t["layer"]) * (_tile_h + 0.02))


func refresh_dim() -> void:
	for id in _tile_nodes.keys():
		var t: Dictionary = model.tiles[id]
		set_candy_dim(_tile_nodes[id], int(t["kind"]), not model.is_free(id))


func _build_tray() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in model.tiles.size():
		var c: Vector2 = host.tile_center(i)
		lo = lo.min(c)
		hi = hi.max(c)
	var cell: Vector2 = host.cell
	var size := (hi - lo + cell * 1.5) * S
	_tray.mesh = RoundBox.build(size.x, size.y, 0.06, 0.25, 0.03, 0.01, 0.01, 6, 3)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.93, 0.7, 0.84)
	m.roughness = 0.55
	_tray.material_override = m
	_tray.position = to3((lo + hi) / 2.0, 0.0)


func _build_belt() -> void:
	for c in _belt_root.get_children():
		c.queue_free()
	var pts: Array = []
	for i in 240:
		pts.append(host.point_at(i / 240.0))
	var base := MeshInstance3D.new()
	base.mesh = _ribbon(pts, 34.0, 0.0, BELT_Y)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.17, 0.11, 0.22)
	bm.roughness = 0.75
	base.material_override = bm
	_belt_root.add_child(base)
	for side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var off := []
		for i in pts.size():
			var p: Vector2 = pts[i]
			var q: Vector2 = pts[(i + 1) % pts.size()]
			var d := (q - p).normalized()
			off.append(p + Vector2(-d.y, d.x) * 36.0 * side)
		rail.mesh = _ribbon(off, 5.0, BELT_Y - 0.04, BELT_Y + 0.05)
		rail.material_override = _rail_mat
		_belt_root.add_child(rail)
	_rail_mat.albedo_color = Color(1.0, 0.5, 0.78)
	_rail_mat.emission_enabled = true
	_rail_mat.emission = Color(1.0, 0.45, 0.75)
	_rail_mat.emission_energy_multiplier = 0.45
	_rail_mat.roughness = 0.3

	_belt_nodes.clear()
	_belt_kind = PackedInt32Array()
	for i in model.slots.size():
		_belt_nodes.append(null)
		_belt_kind.append(-1)


## Faixa fechada ao longo de `pts` com largura 2*half (px), de y0 a y1.
func _ribbon(pts: Array, half: float, y0: float, y1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var inner: Array = []
	var outer: Array = []
	for i in n:
		var p: Vector2 = pts[i]
		var a: Vector2 = pts[(i - 1 + n) % n]
		var b: Vector2 = pts[(i + 1) % n]
		var d := (b - a).normalized()
		var nrm := Vector2(-d.y, d.x)
		inner.append(p - nrm * half)
		outer.append(p + nrm * half)
	for i in n:
		var j := (i + 1) % n
		var a0 := to3(inner[i], y1)
		var a1 := to3(inner[j], y1)
		var b0 := to3(outer[i], y1)
		var b1 := to3(outer[j], y1)
		_quad(st, a0, a1, b1, b0, Vector3.UP)
		var oi0 := to3(outer[i], y0)
		var oj0 := to3(outer[j], y0)
		var on := (b0 - a0).normalized()
		_quad(st, b0, b1, oj0, oi0, on)
		var ii0 := to3(inner[i], y0)
		var ij0 := to3(inner[j], y0)
		_quad(st, a1, a0, ii0, ij0, -on)
	st.generate_normals()
	return st.commit()


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, _n: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)


func _build_collectors() -> void:
	for c in model.collector_kind.size():
		var r: Rect2 = host.collector_rects[c]
		var root := Node3D.new()
		root.position = to3(r.get_center(), 0.0)
		add_child(root)
		var box := MeshInstance3D.new()
		box.mesh = RoundBox.build(r.size.x * S, r.size.y * S, 0.22, 0.22, 0.05, 0.02, 0.02, 6, 3)
		var m := StandardMaterial3D.new()
		m.roughness = 0.35
		box.material_override = m
		root.add_child(box)
		var state := {"root": root, "box": box, "mat": m, "kind": -2, "count": 0,
			"pending": 0, "cooldown": 0.0, "next": [], "target": null, "fill": [], "size": r.size}
		_collectors.append(state)
		_set_collector_kind(c, model.collector_kind[c], false)


func _socket_pos(c: int, i: int) -> Vector3:
	var r: Rect2 = host.collector_rects[c]
	var w := r.size.x / 3.0
	return to3(Vector2(r.position.x + w * (i + 0.5), r.end.y - 38), 0.22)


func _set_collector_kind(c: int, kind: int, animate: bool) -> void:
	var st: Dictionary = _collectors[c]
	st["kind"] = kind
	for f in st["fill"]:
		(f as Node).queue_free()
	st["fill"] = []
	if st["target"] != null:
		(st["target"] as Node).queue_free()
		st["target"] = null
	var m: StandardMaterial3D = st["mat"]
	if kind < 0:
		m.albedo_color = Color(0.25, 0.2, 0.3)
		m.emission_enabled = false
		return
	var col := CandyPainter.color(kind)
	m.albedo_color = col.darkened(0.45)
	m.emission_enabled = true
	m.emission = col.darkened(0.6)
	m.emission_energy_multiplier = 0.4
	var target := make_candy(kind, _tile_w * 0.95)
	var r: Rect2 = host.collector_rects[c]
	target.position = to3(Vector2(r.get_center().x, r.position.y + 50), 0.45) - (st["root"] as Node3D).position
	(st["root"] as Node3D).add_child(target)
	st["target"] = target
	if animate:
		target.scale = Vector3.ZERO
		create_tween().tween_property(target, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- eventos

func on_tap(id: int, slot: int) -> void:
	var node: Node3D = _tile_nodes.get(id)
	if node == null:
		return
	_tile_nodes.erase(id)
	_arriving[slot] = {"node": node, "from": node.position, "t": 0.0}
	refresh_dim()


## Desfazer: o doce sai da esteira e volta para o seu lugar no tabuleiro.
func on_returned(id: int, slot: int) -> void:
	var node: Node3D = null
	if _arriving.has(slot):
		node = _arriving[slot]["node"]
		_arriving.erase(slot)
	else:
		node = _belt_nodes[slot]
		_belt_nodes[slot] = null
		_belt_kind[slot] = -1
	var kind := int(model.tiles[id]["kind"])
	if node == null:
		node = make_candy(kind, _tile_w)
		add_child(node)
	var target := tile_position(id)
	var from := node.position
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		node.position = from.lerp(target, k) + Vector3(0, sin(k * PI) * 1.0, 0)
		node.scale = Vector3.ONE * lerpf(0.8, 1.0, k)
		node.rotation.y = -k * TAU, 0.0, 1.0, 0.35).set_trans(Tween.TRANS_SINE)
	_tile_nodes[id] = node
	refresh_dim()


## Ímã: o doce sai do tabuleiro direto para a caixa.
func on_magnet(id: int, c: int, kind: int) -> void:
	var node: Node3D = _tile_nodes.get(id)
	if node == null:
		node = make_candy(kind, _tile_w)
		add_child(node)
		node.position = tile_position(id)
	_tile_nodes.erase(id)
	var st: Dictionary = _collectors[c]
	var index: int = int(st["count"]) + int(st["pending"]) + _flyers_to(c)
	var delay := -0.07 * _flyers.size()
	_flyers.append({"node": node, "from": node.position, "to": _socket_pos(c, index % 3), "t": delay, "c": c, "kind": kind})
	burst(node.position + Vector3(0, 0.3, 0), Color(0.6, 0.85, 1.0), 10, 1.5)
	refresh_dim()


## Brilho percorrendo a esteira (espaço extra, continuar).
func belt_sparkle() -> void:
	for i in 10:
		var p: Vector2 = host.point_at(i / 10.0)
		burst(to3(p, BELT_Y + 0.1), Color(1.0, 0.85, 0.4), 8, 1.8)


func reject(id: int) -> void:
	var node: Node3D = _tile_nodes.get(id)
	if node == null:
		return
	var base := tile_position(id)
	var tw := create_tween()
	for k in 4:
		tw.tween_property(node, "position", base + Vector3(0.05 * (1 if k % 2 == 0 else -1), 0, 0), 0.04)
	tw.tween_property(node, "position", base, 0.04)


func on_absorbed(slot: int, c: int, kind: int) -> void:
	var node: Node3D
	var from: Vector3
	if _arriving.has(slot):
		node = _arriving[slot]["node"]
		from = node.position
		_arriving.erase(slot)
	else:
		node = _belt_nodes[slot]
		_belt_nodes[slot] = null
		_belt_kind[slot] = -1
		from = node.position if node != null else to3(host.point_at(model.slot_frac(slot)), BELT_Y)
	if node == null:
		node = make_candy(kind, _tile_w * 0.8)
		add_child(node)
	var st: Dictionary = _collectors[c]
	var index: int = int(st["count"]) + int(st["pending"]) + _flyers_to(c)
	_flyers.append({"node": node, "from": from, "to": _socket_pos(c, index % 3), "t": 0.0, "c": c, "kind": kind})


func _flyers_to(c: int) -> int:
	var n := 0
	for f in _flyers:
		if f["c"] == c:
			n += 1
	return n


func on_collector_done(c: int, next_kind: int) -> void:
	(_collectors[c]["next"] as Array).append(next_kind)


func _land(f: Dictionary) -> void:
	var c: int = f["c"]
	var st: Dictionary = _collectors[c]
	var node: Node3D = f["node"]
	if float(st["cooldown"]) > 0.0:
		st["pending"] = int(st["pending"]) + 1
		node.queue_free()
		return
	st["count"] = int(st["count"]) + 1
	node.reparent(st["root"] as Node3D)
	node.scale = Vector3.ONE * 0.75
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3(0.95, 0.55, 0.95), 0.06)
	tw.tween_property(node, "scale", Vector3.ONE * 0.75, 0.14).set_trans(Tween.TRANS_BACK)
	(st["fill"] as Array).append(node)
	host.on_candy_landed(c, int(st["count"]))
	if int(st["count"]) >= FlowModel.NEED:
		st["cooldown"] = DONE_PAUSE
		_celebrate(c)


func _celebrate(c: int) -> void:
	var st: Dictionary = _collectors[c]
	var root: Node3D = st["root"]
	var tw := create_tween()
	tw.tween_property(root, "scale", Vector3(1.12, 1.25, 1.12), 0.08)
	tw.tween_property(root, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	burst(root.position + Vector3(0, 0.4, 0), CandyPainter.color(int(st["kind"])), 40, 3.2)
	host.on_collector_closed(c)


func burst(pos: Vector3, col: Color, amount: int, speed: float) -> void:
	var p := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.045
	mesh.height = 0.09
	mesh.radial_segments = 8
	mesh.rings = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = col.lightened(0.2)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.6
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = m
	p.mesh = mesh
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)


func confetti() -> void:
	for i in 6:
		var x := lerpf(-2.6, 2.6, i / 5.0)
		burst(Vector3(x, 1.0, randf_range(-3.0, 2.0)), CandyPainter.color(randi() % CandyPainter.COUNT), 50, 6.0)


func shake_camera(amount: float) -> void:
	_shake = amount


func set_warning(level: float) -> void:
	var base := Color(1.0, 0.45, 0.75)
	var warn := Color(1.0, 0.15, 0.15)
	var pulse := 0.5 + 0.5 * sin(_time * 12.0)
	_rail_mat.emission = base.lerp(warn, level * (0.6 + 0.4 * pulse))
	_rail_mat.albedo_color = Color(1.0, 0.5, 0.78).lerp(warn, level * 0.7)
	_rail_mat.emission_energy_multiplier = 0.45 + level * 1.6 * pulse


# ---------------------------------------------------------------- quadro

func _process(delta: float) -> void:
	if model == null or _body_mesh == null:
		return
	_time += delta
	_update_stripes()
	_update_belt(delta)
	_update_flyers(delta)
	_update_collectors(delta)
	# Câmera: leve respiração + tremor.
	_shake = maxf(0.0, _shake - delta * 2.5)
	var sway := Vector3(sin(_time * 0.35) * 0.03, 0, cos(_time * 0.27) * 0.02)
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.08
	camera.transform = _cam_base.translated(sway + jitter)


func _update_stripes() -> void:
	var mm := _stripes.multimesh
	var n := mm.instance_count
	var shift := fposmod(model.offset / model.slots.size(), 1.0)
	for i in n:
		var f := (i + shift * n) / n
		var p: Vector2 = host.point_at(f)
		var q: Vector2 = host.point_at(f + 0.002)
		var d := q - p
		var ang := atan2(d.x, d.y)
		var basis := Basis(Vector3.UP, ang + PI / 2)
		mm.set_instance_transform(i, Transform3D(basis, to3(p, BELT_Y + 0.001)))


func _update_belt(delta: float) -> void:
	for s in model.slots.size():
		var kind := model.slots[s]
		var pos := to3(host.point_at(model.slot_frac(s)), BELT_Y)
		if _arriving.has(s):
			var a: Dictionary = _arriving[s]
			a["t"] += delta
			var k := clampf(a["t"] / FLY_TIME, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - k, 3)
			var node: Node3D = a["node"]
			node.position = (a["from"] as Vector3).lerp(pos, e) + Vector3(0, sin(k * PI) * 1.1, 0)
			var sc := lerpf(1.0, 0.8, e)
			node.scale = Vector3.ONE * sc
			node.rotation.y = k * TAU
			if k >= 1.0:
				_arriving.erase(s)
				_belt_nodes[s] = node
				_belt_kind[s] = kind
				node.rotation.y = 0
				host.on_candy_on_belt()
			continue
		if kind < 0:
			if _belt_nodes[s] != null:
				(_belt_nodes[s] as Node).queue_free()
				_belt_nodes[s] = null
			continue
		var node2: Node3D = _belt_nodes[s]
		if node2 == null:
			node2 = make_candy(kind, _tile_w)
			node2.scale = Vector3.ONE * 0.8
			add_child(node2)
			_belt_nodes[s] = node2
		node2.position = pos + Vector3(0, absf(sin(_time * 6.0 + s)) * 0.02, 0)


func _update_flyers(delta: float) -> void:
	var done: Array = []
	for f in _flyers:
		f["t"] += delta
		if float(f["t"]) < 0.0:
			continue
		var k := clampf(f["t"] / DROP_TIME, 0.0, 1.0)
		var node: Node3D = f["node"]
		var e := 1.0 - pow(1.0 - k, 2)
		node.position = (f["from"] as Vector3).lerp(f["to"], e) + Vector3(0, sin(k * PI) * 0.9, 0)
		node.scale = Vector3.ONE * lerpf(0.8, 0.75, k)
		if k >= 1.0:
			done.append(f)
	for f in done:
		_flyers.erase(f)
		if f.get("vanish", false):
			var vn: Node3D = f["node"]
			for i in 5:
				burst(vn.position, Color.from_hsv(i / 5.0, 0.7, 1.0), 14, 3.0)
			vn.queue_free()
			continue
		var st: Dictionary = _collectors[f["c"]]
		node_to_local(f, st)
		_land(f)


func node_to_local(f: Dictionary, st: Dictionary) -> void:
	var node: Node3D = f["node"]
	var root: Node3D = st["root"]
	node.position = f["to"]
	if node.get_parent() != self and node.get_parent() != root:
		node.reparent(self)


func _update_collectors(delta: float) -> void:
	for c in _collectors.size():
		var st: Dictionary = _collectors[c]
		var target: Node3D = st["target"]
		if target != null:
			target.rotation.y = _time * 1.2 + c
			target.position.y = 0.45 + sin(_time * 2.4 + c) * 0.05
		if float(st["cooldown"]) > 0.0:
			st["cooldown"] = float(st["cooldown"]) - delta
			if float(st["cooldown"]) <= 0.0:
				var nxt: Array = st["next"]
				var kind: int = nxt.pop_front() if not nxt.is_empty() else model.collector_kind[c]
				var pending: int = st["pending"]
				st["count"] = 0
				st["pending"] = 0
				_set_collector_kind(c, kind, true)
				for i in pending:
					var node := make_candy(kind, _tile_w * 0.8)
					add_child(node)
					node.position = _socket_pos(c, i)
					_land({"node": node, "c": c})


# ---------------------------------------------------------------- câmera e toque

## Afasta a câmera até o conteúdo caber na área da tela pedida.
func fit_camera() -> void:
	var content: Rect2 = host.content_rect()
	var screen: Rect2 = host.screen_rect_for_3d()
	var center := to3(content.get_center(), 0.0)
	# Telas mais altas: câmera mais de cima, para o conteúdo ocupar a altura.
	var aspect := screen.size.y / maxf(screen.size.x, 1.0)
	var pitch := deg_to_rad(lerpf(-56.0, -74.0, clampf((aspect - 1.45) / 0.6, 0.0, 1.0)))
	var basis := Basis.from_euler(Vector3(pitch, 0, 0))
	var dir := basis.z
	var corners := [content.position, Vector2(content.end.x, content.position.y), content.end, Vector2(content.position.x, content.end.y)]
	var shift := Vector3.ZERO
	var dist := 10.0
	for pass_i in 4:
		var lo := 2.0
		var hi := 60.0
		for it in 28:
			var mid := (lo + hi) / 2.0
			camera.transform = Transform3D(basis, center + shift + dir * mid)
			var ok := true
			for p in corners:
				if not screen.has_point(camera.unproject_position(to3(p, 0.0))):
					ok = false
					break
			if ok:
				hi = mid
			else:
				lo = mid
		dist = hi
		camera.transform = Transform3D(basis, center + shift + dir * dist)
		# Centraliza na vertical.
		var top := camera.unproject_position(to3(content.get_center() - Vector2(0, content.size.y / 2.0), 0.0)).y
		var bottom := camera.unproject_position(to3(content.get_center() + Vector2(0, content.size.y / 2.0), 0.0)).y
		var px_per_m := (bottom - top) / (content.size.y * S)
		if px_per_m <= 0.0:
			break
		shift.z += ((top + bottom) / 2.0 - screen.get_center().y) / px_per_m
	_cam_base = Transform3D(basis, center + shift + dir * dist)
	camera.transform = _cam_base


## Doce livre ou não sob o ponto da tela (o de cima primeiro), ou -1.
func pick(screen_pos: Vector2) -> int:
	var best := -1
	var best_key := -INF
	var half := _tile_w / 2.0
	for id in _tile_nodes.keys():
		var node: Node3D = _tile_nodes[id]
		var top := tile_position(id) + Vector3(0, _tile_h, 0)
		var pts := PackedVector2Array()
		for off in [Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(half, 0, half), Vector3(-half, 0, half)]:
			pts.append(camera.unproject_position(top + off))
		if Geometry2D.is_point_in_polygon(screen_pos, pts):
			var key := top.y * 100.0 + top.z
			if key > best_key:
				best_key = key
				best = id
	return best
