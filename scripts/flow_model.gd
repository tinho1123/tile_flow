class_name FlowModel
extends RefCounted
## Regras do Tile Flow, sem nada de tela (testável em modo headless).
##
## A esteira é um laço com `slots.size()` posições que giram sem parar.
## Tocar numa peça livre a coloca numa posição vazia da esteira. Cada coletor
## fica num ponto fixo do laço (fração 0..1) e pede um desenho; quando uma
## peça desse desenho passa por ele e há vaga, ela entra. Três peças fecham o
## coletor, que recebe o próximo desenho da fila.
## Derrota: esteira lotada dando uma volta inteira sem entregar nada.
## Vitória: tabuleiro e esteira vazios.

signal placed(tile_id: int, slot: int)
signal absorbed(slot: int, collector: int, kind: int)
signal collector_done(collector: int, next_kind: int)
signal won
signal lost
signal returned(tile_id: int, slot: int)
signal magnet_pulled(tile_id: int, collector: int, kind: int)

const ACTIVE := 3
const NEED := 3

var level := 1
var tiles: Array = []
var gone: Array = []
var queue: Array = []
var order_rank := {}   ## peça -> posição na ordem de solução
var queue_next := 0
var collector_kind: PackedInt32Array = PackedInt32Array()
var collector_count: PackedInt32Array = PackedInt32Array()
## Posição de cada coletor no laço (0..1). A tela ajusta conforme o layout.
var collector_frac: PackedFloat32Array = PackedFloat32Array([0.62, 0.68, 0.74])
var slots: PackedInt32Array = PackedInt32Array()
var slot_tile: PackedInt32Array = PackedInt32Array()  ## peça em cada posição
var history: Array = []                                ## peças tocadas, em ordem
var revives := 0
var capacity := 7
var speed := 1.8  ## posições por segundo
var offset := 0.0
var full_travel := 0.0
var state := "playing"
var taps := 0


func setup(level_number: int, seed_value: int = -1) -> void:
	var data := LevelGen.generate(level_number, seed_value)
	var p: Dictionary = data["params"]
	level = level_number
	tiles = data["tiles"]
	queue = data["queue"]
	order_rank = {}
	var order: Array = data["order"]
	for i in order.size():
		order_rank[order[i]] = i
	gone = []
	queue_next = 0
	capacity = p["capacity"]
	speed = p["speed"]
	slots = PackedInt32Array()
	slots.resize(int(p["slots"]))
	slots.fill(-1)
	slot_tile = PackedInt32Array()
	slot_tile.resize(slots.size())
	slot_tile.fill(-1)
	history = []
	revives = 0
	offset = 0.0
	full_travel = 0.0
	state = "playing"
	taps = 0
	collector_kind = PackedInt32Array()
	collector_count = PackedInt32Array()
	for i in ACTIVE:
		collector_kind.append(_pop_queue())
		collector_count.append(0)


func _pop_queue() -> int:
	if queue_next >= queue.size():
		return -1
	queue_next += 1
	return queue[queue_next - 1]


func remaining_collectors() -> int:
	var active := 0
	for k in collector_kind:
		if k >= 0:
			active += 1
	return active + queue.size() - queue_next


func occupied() -> int:
	var n := 0
	for s in slots:
		if s >= 0:
			n += 1
	return n


func alive_count() -> int:
	return tiles.size() - gone.size()


func is_free(id: int) -> bool:
	return not gone.has(id) and LevelGen.is_free(tiles, id, gone)


func slot_frac(i: int) -> float:
	return fposmod((i + offset) / slots.size(), 1.0)


## Posição vazia mais próxima de `frac` no laço (ou -1).
func empty_slot_near(frac: float) -> int:
	var best := -1
	var best_d := 2.0
	for i in slots.size():
		if slots[i] >= 0:
			continue
		var d := absf(slot_frac(i) - frac)
		d = minf(d, 1.0 - d)
		if d < best_d:
			best_d = d
			best = i
	return best


## Toca numa peça. Retorna a posição da esteira usada, ou -1 se não pode.
func tap(id: int, slot: int = -1) -> int:
	if state != "playing" or id < 0 or id >= tiles.size():
		return -1
	if not is_free(id) or occupied() >= capacity:
		return -1
	if slot < 0 or slots[slot] >= 0:
		slot = empty_slot_near(0.0)
	gone.append(id)
	slots[slot] = int(tiles[id]["kind"])
	slot_tile[slot] = id
	history.append(id)
	taps += 1
	placed.emit(id, slot)
	return slot


func step(dt: float) -> void:
	if state != "playing":
		return
	var n := slots.size()
	var move := speed * dt / n
	var delivered := false
	for i in n:
		if slots[i] < 0:
			continue
		var f := slot_frac(i)
		for c in collector_kind.size():
			var kind := collector_kind[c]
			if kind != slots[i] or collector_count[c] >= NEED:
				continue
			var ahead := fposmod(collector_frac[c] - f, 1.0)
			if ahead < move:
				_deliver(i, c)
				delivered = true
				break
	offset += speed * dt

	if occupied() >= capacity and not delivered:
		full_travel += speed * dt
		if full_travel >= n:
			state = "lost"
			lost.emit()
	else:
		full_travel = 0.0

	if alive_count() == 0 and occupied() == 0:
		state = "won"
		won.emit()


func _deliver(slot: int, c: int) -> void:
	var kind := slots[slot]
	slots[slot] = -1
	slot_tile[slot] = -1
	collector_count[c] += 1
	absorbed.emit(slot, c, kind)
	_check_full(c)


func _check_full(c: int) -> void:
	if collector_count[c] >= NEED:
		var next := _pop_queue()
		collector_kind[c] = next
		collector_count[c] = 0
		collector_done.emit(c, next)


# ---------------------------------------------------------------- boosters

## Devolve ao tabuleiro o último doce tocado que ainda está na esteira.
## Ele volta livre: tudo o que o cobria já tinha saído antes dele.
func undo() -> int:
	if state != "playing":
		return -1
	for h in range(history.size() - 1, -1, -1):
		var id: int = history[h]
		var slot := slot_tile.find(id)
		if slot < 0:
			continue
		slots[slot] = -1
		slot_tile[slot] = -1
		history.remove_at(h)
		gone.erase(id)
		full_travel = 0.0
		returned.emit(id, slot)
		return id
	return -1


## Ímã: puxa do tabuleiro, direto para as caixas, os doces livres que as
## caixas abertas ainda pedem. Retorna quantos doces foram puxados.
func magnet() -> int:
	if state != "playing":
		return 0
	var pulled := 0
	for c in collector_kind.size():
		var kind := collector_kind[c]
		if kind < 0:
			continue
		var need := NEED - collector_count[c]
		while need > 0:
			# Entre os livres dessa cor, o que a solução usaria primeiro.
			var found := -1
			for id in tiles.size():
				if not gone.has(id) and int(tiles[id]["kind"]) == kind and is_free(id):
					if found < 0 or int(order_rank[id]) < int(order_rank[found]):
						found = id
			if found < 0:
				break
			gone.append(found)
			collector_count[c] += 1
			need -= 1
			pulled += 1
			magnet_pulled.emit(found, c, kind)
		_check_full(c)
	full_travel = 0.0
	return pulled


## +n posições de capacidade na esteira até o fim do nível.
func add_capacity(n: int) -> void:
	capacity = mini(capacity + n, slots.size() - 2)
	full_travel = 0.0


## Continuar depois de perder: esteira com +2 de capacidade.
func revive() -> void:
	if state != "lost":
		return
	state = "playing"
	revives += 1
	add_capacity(2)


func can_undo() -> bool:
	for id in history:
		if slot_tile.has(id):
			return true
	return false


func can_magnet() -> bool:
	for c in collector_kind.size():
		var kind := collector_kind[c]
		if kind < 0:
			continue
		for id in tiles.size():
			if not gone.has(id) and int(tiles[id]["kind"]) == kind and is_free(id):
				return true
	return false
