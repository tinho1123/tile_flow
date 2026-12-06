class_name Pictures
extends RefCounted
## Imagens dos capítulos em pixel art 12x12. Cada capítulo tem 5 níveis; cada
## coletor fechado pinta uma parte da imagem do capítulo.

const LEVELS_PER_CHAPTER := 5

const PALETTE := {
	".": Color(0, 0, 0, 0),
	"k": Color(0.25, 0.15, 0.12),
	"w": Color(1, 0.97, 0.92),
	"p": Color(1, 0.55, 0.75),
	"P": Color(0.88, 0.3, 0.55),
	"r": Color(0.92, 0.22, 0.28),
	"y": Color(1, 0.82, 0.3),
	"b": Color(0.62, 0.42, 0.25),
	"B": Color(0.45, 0.28, 0.16),
	"c": Color(0.45, 0.85, 0.95),
	"g": Color(0.35, 0.75, 0.4),
	"o": Color(1, 0.6, 0.2),
}

const IMAGES := [
	{
		"name": "Cupcake",
		"rows": [
			".....rr.....",
			"....rrrr....",
			"...wwpwwww..",
			"..wwppppww..",
			"..ppppPpppp.",
			".pppPpppPpp.",
			".pppppppppp.",
			"..bBbBbBbB..",
			"..bBbBbBbB..",
			"...bBbBbBb..",
			"...bBbBbBb..",
			"....bbbbb...",
		],
	},
	{
		"name": "Sorvete",
		"rows": [
			"....pppp....",
			"...pppppp...",
			"...ppPppp...",
			"..cccccccc..",
			"..ccwcccwc..",
			"..cccccccc..",
			"...yyyyyy...",
			"...yoyyoy...",
			"....yyyy....",
			"....yoyy....",
			".....yy.....",
			".....yy.....",
		],
	},
	{
		"name": "Melancia",
		"rows": [
			"............",
			"............",
			"rrrrrrrrrrrr",
			"rrkrrrrkrrrr",
			".rrrrkrrrrr.",
			".rrrrrrrkrr.",
			"..rrkrrrrr..",
			"..wwwwwwww..",
			"...gggggg...",
			"....gggg....",
			"............",
			"............",
		],
	},
]


static func chapter_of(level: int) -> int:
	return (maxi(level, 1) - 1) / LEVELS_PER_CHAPTER


static func image_for(level: int) -> Dictionary:
	return IMAGES[chapter_of(level) % IMAGES.size()]


## Células pintáveis (não transparentes) em ordem fixa e embaralhada.
static func reveal_order(image: Dictionary, seed_value: int) -> Array:
	var cells: Array = []
	var rows: Array = image["rows"]
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] != ".":
				cells.append(Vector2i(x, y))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp
	return cells


## Fração da imagem já pintada: níveis anteriores do capítulo + progresso do atual.
static func progress(level: int, level_fraction: float) -> float:
	var done := (maxi(level, 1) - 1) % LEVELS_PER_CHAPTER
	return clampf((done + level_fraction) / LEVELS_PER_CHAPTER, 0.0, 1.0)


static func draw(ci: CanvasItem, level: int, fraction: float, r: Rect2) -> void:
	var image := image_for(level)
	var rows: Array = image["rows"]
	var n := rows.size()
	var px := minf(r.size.x, r.size.y) / n
	var origin := r.get_center() - Vector2(px, px) * n / 2.0
	var order := reveal_order(image, chapter_of(level) * 31 + 7)
	var shown := int(round(order.size() * fraction))
	var lit := {}
	for i in shown:
		lit[order[i]] = true
	for y in n:
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if ch == ".":
				continue
			var cell := Rect2(origin + Vector2(x, y) * px, Vector2(px, px)).grow(-0.5)
			if lit.has(Vector2i(x, y)):
				ci.draw_rect(cell, PALETTE[ch])
			else:
				ci.draw_rect(cell, Color(1, 1, 1, 0.1))
