extends SceneTree
## Joga N níveis seguindo a ordem de solução e confere que todos são vencíveis.
## Uso: godot --headless --path . -s tests/test_levels.gd -- 300

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var count := 300 if args.is_empty() else int(args[0])
	var failures := 0
	var total_tiles := 0
	var revive_levels := 0
	for lv in range(1, count + 1):
		var data := LevelGen.generate(lv)
		var tiles: Array = data["tiles"]
		var order: Array = data["order"]
		total_tiles += tiles.size()
		var rainbow_n := 0
		for t in tiles:
			if t["rainbow"]:
				rainbow_n += 1
		if (tiles.size() - rainbow_n) % 3 != 0 or tiles.size() < LevelGen.MIN_TILES:
			push_error("nível %d: %d peças" % [lv, tiles.size()])
			failures += 1
			continue
		# Cada desenho aparece em múltiplos de 3.
		var counts := {}
		for t in tiles:
			if not t["rainbow"]:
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
				var nid: int = order[next]
				if m.tappable(nid):
					m.tap(nid)
					next += 1
				elif not m.is_free(nid):
					push_error("nível %d: toque %d recusado (peça coberta)" % [lv, next])
					break
				# embrulhado: espera caixas fecharem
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
		while (b.state == "playing" or (b.state == "lost" and b.revives < 2)) and time < 600.0:
			if b.state == "lost":
				b.revive()
				if b.revives == 1:
					revive_levels += 1
			if used < 8 and rng.randf() < 0.01 and b.can_magnet():
				b.magnet()
				used += 1
			if used < 8 and rng.randf() < 0.01 and b.can_undo():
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
	var wraps := 0
	var rains := 0
	for lv in range(1, count + 1):
		for t in LevelGen.generate(lv)["tiles"]:
			wraps += 1 if int(t["wrap"]) > 0 else 0
			rains += 1 if t["rainbow"] else 0
	print("Embrulhados: %d · arco-íris: %d" % [wraps, rains])
	print("Com boosters, níveis em que o jogador simulado precisou continuar: %d" % revive_levels)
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
		if not m.gone.has(id) and m.tappable(id) and need.get(int(m.tiles[id]["kind"]), 0) > 0:
			return id
	for id in order:
		if not m.gone.has(id) and m.tappable(id):
			return id
	return -1
