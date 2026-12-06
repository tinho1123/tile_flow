extends SceneTree
## Joga N níveis seguindo a ordem de solução e confere que todos são vencíveis.
## Uso: godot --headless --path . -s tests/test_levels.gd -- 300

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var count := 300 if args.is_empty() else int(args[0])
	var failures := 0
	var total_tiles := 0
	for lv in range(1, count + 1):
		var data := LevelGen.generate(lv)
		var tiles: Array = data["tiles"]
		var order: Array = data["order"]
		total_tiles += tiles.size()
		if tiles.size() % 3 != 0 or tiles.size() < LevelGen.MIN_TILES:
			push_error("nível %d: %d peças" % [lv, tiles.size()])
			failures += 1
			continue
		# Cada desenho aparece em múltiplos de 3.
		var counts := {}
		for t in tiles:
			counts[t["kind"]] = counts.get(t["kind"], 0) + 1
		for k in counts:
			if counts[k] % 3 != 0:
				push_error("nível %d: desenho %d com %d peças" % [lv, k, counts[k]])
				failures += 1
		# Simulação: toca na ordem de solução sempre que houver vaga.
		var m := FlowModel.new()
		m.setup(lv)
		var next := 0
		var time := 0.0
		while m.state == "playing" and time < 600.0:
			if next < order.size() and m.occupied() < m.capacity:
				if m.tap(order[next]) < 0:
					push_error("nível %d: toque %d recusado (peça presa)" % [lv, next])
					break
				next += 1
			m.step(1.0 / 30.0)
			time += 1.0 / 30.0
		if m.state != "won":
			push_error("nível %d: terminou '%s' em %.0fs" % [lv, m.state, time])
			failures += 1
		# Mesmo nível usando boosters ao acaso no meio da partida.
		var b := FlowModel.new()
		b.setup(lv)
		var rng := RandomNumberGenerator.new()
		rng.seed = lv
		time = 0.0
		var used := 0
		while b.state == "playing" and time < 600.0:
			if rng.randf() < 0.01 and b.can_magnet():
				b.magnet()
				used += 1
			if rng.randf() < 0.01 and b.can_undo():
				b.undo()
				used += 1
			if b.occupied() < b.capacity:
				var pick := _smart_pick(b, order)
				if pick >= 0 and b.tap(pick) < 0:
					push_error("nível %d (boosters): toque recusado" % lv)
			b.step(1.0 / 30.0)
			time += 1.0 / 30.0
		if b.state != "won":
			push_error("nível %d (boosters, %d usos): terminou '%s'" % [lv, used, b.state])
			failures += 1
	print("Níveis testados: %d · peças em média: %.1f · falhas: %d" % [count, float(total_tiles) / count, failures])
	quit(1 if failures > 0 else 0)


## Prefere um doce livre que alguma caixa aberta ainda precisa (descontando
## o que já está na esteira); senão, segue a ordem de solução.
func _smart_pick(m: FlowModel, order: Array) -> int:
	var need := {}
	for c in m.collector_kind.size():
		var k := m.collector_kind[c]
		if k >= 0:
			need[k] = need.get(k, 0) + FlowModel.NEED - m.collector_count[c]
	for s in m.slots:
		if s >= 0 and need.has(s):
			need[s] -= 1
	for id in order:
		if not m.gone.has(id) and m.is_free(id) and need.get(int(m.tiles[id]["kind"]), 0) > 0:
			return id
	for id in order:
		if not m.gone.has(id) and m.is_free(id):
			return id
	return -1
