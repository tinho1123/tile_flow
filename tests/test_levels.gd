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
	print("Níveis testados: %d · peças em média: %.1f · falhas: %d" % [count, float(total_tiles) / count, failures])
	quit(1 if failures > 0 else 0)
