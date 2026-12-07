class_name LevelGen
extends RefCounted
## Gera níveis do Sugar Loop com solução garantida.
##
## Peças ficam em camadas (como no mahjong solitaire). Uma peça está livre
## quando nenhuma peça de camada acima a cobre. O gerador remove as peças em
## uma ordem aleatória válida (sempre uma peça livre) e agrupa essa ordem de
## 3 em 3: cada grupo vira um coletor, e todas as peças do grupo recebem a
## cor daquele coletor. Seguir essa ordem sempre vence o nível.

## Tipos de doce (cores), ver CandyPainter.
const KIND_POOL := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]

const MIN_TILES := 9
## Doce arco-íris (curinga). Não pertence a nenhum trio.
const RAINBOW := 100
## Níveis em que cada obstáculo começa a aparecer.
const WRAP_FROM := 8
const RAINBOW_FROM := 14


static func is_hard(level: int) -> bool:
	return level >= 5 and level % 5 == 0


## Dificuldade em dente de serra: a cada 5 níveis um nível difícil (e o fim
## de capítulo), com esteira menor, uma cor a mais e esteira mais rápida.
static func params(level: int) -> Dictionary:
	var n: int = maxi(level, 1)
	var hard := is_hard(n)
	var capacity := 7 if n < 10 else 6
	var kinds := clampi(2 + n, 3, 8)
	var speed := minf(1.6 + n * 0.04, 2.3)
	if hard:
		capacity -= 1
		kinds = mini(kinds + 1, 9)
		speed += 0.15
	return {
		"layers": clampi(1 + (n - 1) / 3, 1, 4),
		"cols": 6 if n < 6 else 7,
		"rows": 5 if n < 4 else 6,
		"density": minf(0.6 + n * 0.025, 0.85),
		"kinds": kinds,
		"capacity": capacity,
		"slots": 16,
		"speed": speed,
		"hard": hard,
		"wraps": clampi(2 + (n - WRAP_FROM) / 6, 2, 8) if n >= WRAP_FROM else 0,
		"rainbows": (1 + (1 if n % 3 == 0 else 0)) if n >= RAINBOW_FROM else 0,
	}


static func seed_for(level: int) -> int:
	return level * 7919 + 13


## Retorna {"tiles": Array[Dictionary], "order": Array[int], "queue": Array[int], "params": Dictionary}.
## Cada peça: {"id", "layer", "pos" (Vector2, em células), "kind", "wrap", "rainbow"}.
## "wrap" > 0: doce embrulhado; desembrulha depois de "wrap" caixas fechadas.
static func generate(level: int, seed_value: int = -1) -> Dictionary:
	var p := params(level)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(level) if seed_value < 0 else seed_value

	var tiles: Array = []
	var layers: int = p["layers"]
	var density: float = p["density"]
	for l in layers:
		var cols: int = int(p["cols"]) - l
		var rows: int = int(p["rows"]) - l
		for r in rows:
			for c in cols:
				var pos := Vector2(c + l * 0.5, r + l * 0.5)
				var chance := density if l == 0 else density * 0.8
				if rng.randf() > chance:
					continue
				if l > 0 and not _supported(tiles, l, pos):
					continue
				tiles.append({"layer": l, "pos": pos, "kind": -1, "wrap": 0, "rainbow": false})

	# Garante o mínimo de peças preenchendo a camada de baixo.
	if tiles.size() < MIN_TILES:
		for r in int(p["rows"]):
			for c in int(p["cols"]):
				var pos0 := Vector2(c, r)
				if not _has_at(tiles, 0, pos0):
					tiles.append({"layer": 0, "pos": pos0, "kind": -1, "wrap": 0, "rainbow": false})
				if tiles.size() >= MIN_TILES:
					break
			if tiles.size() >= MIN_TILES:
				break

	# Doces comuns em múltiplo de 3 (os arco-íris ficam de fora dos trios).
	var rainbows: int = p["rainbows"]
	while (tiles.size() - rainbows) % 3 != 0:
		var free := _free_indices(tiles, [])
		tiles.remove_at(free[rng.randi() % free.size()])

	for i in tiles.size():
		tiles[i]["id"] = i

	# Ordem de remoção válida.
	var removed: Array = []
	var order: Array = []
	while order.size() < tiles.size():
		var free_now := _free_indices(tiles, removed)
		var pick: int = free_now[rng.randi() % free_now.size()]
		order.append(pick)
		removed.append(pick)

	# Arco-íris: alguns doces da ordem (nunca os 3 primeiros) viram curinga.
	var regular: Array = order.duplicate()
	for r in rainbows:
		var idx := rng.randi_range(3, regular.size() - 1)
		var rid: int = regular[idx]
		tiles[rid]["kind"] = RAINBOW
		tiles[rid]["rainbow"] = true
		regular.remove_at(idx)

	# Desenhos: sorteia o conjunto do nível e percorre em ciclos embaralhados,
	# para que todos apareçam.
	var pool := KIND_POOL.duplicate()
	_shuffle(pool, rng)
	var kinds := pool.slice(0, int(p["kinds"]))
	var bag: Array = []
	var queue: Array = []
	for g in regular.size() / 3:
		if bag.is_empty():
			bag = kinds.duplicate()
			_shuffle(bag, rng)
		var k: int = bag.pop_back()
		queue.append(k)
		for j in 3:
			tiles[regular[g * 3 + j]]["kind"] = k

	# Embrulhados: o doce na posição j da ordem só é necessário depois que os
	# j/3 trios anteriores foram tocados. Como até 3 caixas abertas podem
	# dividir doces da mesma cor sem fechar, garantimos só j/3 - 2 caixas
	# fechadas; o número do embrulho fica <= j/3 - 2.
	var candidates: Array = []
	for j in regular.size():
		if j / 3 - 2 >= 1:
			candidates.append(j)
	_shuffle(candidates, rng)
	for w in mini(int(p["wraps"]), candidates.size()):
		var j: int = candidates[w]
		tiles[regular[j]]["wrap"] = rng.randi_range(1, mini(3, j / 3 - 2))

	return {"tiles": tiles, "order": order, "queue": queue, "params": p}


static func overlaps(a: Vector2, b: Vector2) -> bool:
	return absf(a.x - b.x) < 0.99 and absf(a.y - b.y) < 0.99


## Livre = nenhuma peça (ainda no tabuleiro) de camada acima a cobre.
static func is_free(tiles: Array, idx: int, gone: Array) -> bool:
	var t: Dictionary = tiles[idx]
	for j in tiles.size():
		if j == idx or gone.has(j):
			continue
		var o: Dictionary = tiles[j]
		if int(o["layer"]) > int(t["layer"]) and overlaps(o["pos"], t["pos"]):
			return false
	return true


static func _free_indices(tiles: Array, gone: Array) -> Array:
	var out: Array = []
	for i in tiles.size():
		if not gone.has(i) and is_free(tiles, i, gone):
			out.append(i)
	return out


static func _supported(tiles: Array, layer: int, pos: Vector2) -> bool:
	for t in tiles:
		if int(t["layer"]) == layer - 1 and overlaps(t["pos"], pos):
			return true
	return false


static func _has_at(tiles: Array, layer: int, pos: Vector2) -> bool:
	for t in tiles:
		if int(t["layer"]) == layer and (t["pos"] as Vector2).is_equal_approx(pos):
			return true
	return false


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
