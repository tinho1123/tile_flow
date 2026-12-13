extends SceneTree
## Confere os horários que Notifier.plan() agenda.
## Uso: godot --headless --path . -s tests/test_notifications.gd

var failures := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		push_error(msg)


func find(plan: Array, id: int) -> Dictionary:
	for n in plan:
		if n["id"] == id:
			return n
	return {}


func _init() -> void:
	var s := SaveData.new()
	var max_lives := RemoteConfig.num("lives_max")
	var regen := RemoteConfig.num("life_regen_min") * 60
	var t10 := {"hour": 10, "minute": 0, "second": 0}
	var t20 := {"hour": 20, "minute": 0, "second": 0}

	# Vidas cheias: nenhum aviso de vidas.
	s.lives = max_lives
	s.lives_ts = SaveData.now()
	s.daily_last = ""
	var p := Notifier.plan(s, t10)
	check(find(p, Notifier.ID_LIVES).is_empty(), "não deveria avisar vidas com vidas cheias")

	# Faltando 2 vidas, recarga recém-iniciada: ~2 recargas.
	s.lives = max_lives - 2
	s.lives_ts = SaveData.now()
	p = Notifier.plan(s, t10)
	var lives := find(p, Notifier.ID_LIVES)
	check(not lives.is_empty(), "deveria avisar vidas")
	check(absi(int(lives.get("delay", 0)) - 2 * regen) <= 2, "atraso das vidas: %s" % lives.get("delay"))

	# Vidas infinitas: sem aviso.
	s.infinite_until = SaveData.now() + 3600
	check(find(Notifier.plan(s, t10), Notifier.ID_LIVES).is_empty(), "vidas infinitas não deveriam avisar")
	s.infinite_until = 0.0

	# Presente: não pego, 10h -> hoje às 19h (9h).
	var daily := find(Notifier.plan(s, t10), Notifier.ID_DAILY)
	check(int(daily["delay"]) == 9 * 3600, "presente às 19h de hoje: %d" % int(daily["delay"]))
	# Não pego, 20h -> amanhã às 19h (23h).
	daily = find(Notifier.plan(s, t20), Notifier.ID_DAILY)
	check(int(daily["delay"]) == 23 * 3600, "presente amanhã 19h (20h agora): %d" % int(daily["delay"]))
	# Já pego hoje, 10h -> amanhã 19h (33h).
	s.daily_last = SaveData.today()
	daily = find(Notifier.plan(s, t10), Notifier.ID_DAILY)
	check(int(daily["delay"]) == 33 * 3600, "presente já pego: amanhã 19h: %d" % int(daily["delay"]))

	# Lembrete de 3 dias, sempre no futuro e perto das 19h.
	var cb := find(Notifier.plan(s, t20), Notifier.ID_COMEBACK)
	check(int(cb["delay"]) == 3 * 86400 - 3600, "lembrete de 3 dias: %d" % int(cb["delay"]))

	print("Notificações: %s" % ("ok" if failures == 0 else "%d falhas" % failures))
	quit(1 if failures > 0 else 0)
