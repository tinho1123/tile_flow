class_name SaveData
extends RefCounted
## Progresso e economia do jogador, salvos em user://save.cfg.

const PATH := "user://save.cfg"
const BOOSTERS := ["undo", "magnet", "space"]

var level := 1
var coins := 0
var lives := 5
var lives_ts := 0.0            ## quando a próxima vida começou a recarregar
var infinite_until := 0.0      ## vidas infinitas até (unix)
var boosters := {"undo": 0, "magnet": 0, "space": 0}
var remove_ads := false
var payer := false             ## já comprou qualquer coisa
var purchases: Array = []
var starter_seen_at := 0.0     ## quando a oferta do pacote inicial apareceu
var offers_seen: Array = []    ## ofertas únicas já mostradas
var daily_last := ""           ## último dia em que pegou a recompensa
var daily_streak := 0
var sessions := 0
var sound := true
var music := true
var notif_on := true          ## notificações ligadas nas configurações
var notif_asked := false      ## já perguntamos se quer avisos
var first_launch := true


static func now() -> float:
	return Time.get_unix_time_from_system()


static func today() -> String:
	return Time.get_date_string_from_system()


func load_file() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		_new_player()
		return
	first_launch = false
	level = int(cfg.get_value("p", "level", 1))
	coins = int(cfg.get_value("p", "coins", 0))
	lives = int(cfg.get_value("p", "lives", RemoteConfig.num("lives_max")))
	lives_ts = float(cfg.get_value("p", "lives_ts", now()))
	infinite_until = float(cfg.get_value("p", "infinite_until", 0.0))
	var b = cfg.get_value("p", "boosters", {})
	for k in BOOSTERS:
		boosters[k] = int(b.get(k, 0)) if b is Dictionary else 0
	remove_ads = bool(cfg.get_value("p", "remove_ads", false))
	payer = bool(cfg.get_value("p", "payer", false))
	purchases = cfg.get_value("p", "purchases", [])
	starter_seen_at = float(cfg.get_value("p", "starter_seen_at", 0.0))
	offers_seen = cfg.get_value("p", "offers_seen", [])
	daily_last = str(cfg.get_value("p", "daily_last", ""))
	daily_streak = int(cfg.get_value("p", "daily_streak", 0))
	sessions = int(cfg.get_value("p", "sessions", 0))
	sound = bool(cfg.get_value("s", "sound", true))
	music = bool(cfg.get_value("s", "music", true))
	notif_on = bool(cfg.get_value("s", "notif_on", true))
	notif_asked = bool(cfg.get_value("s", "notif_asked", false))


func _new_player() -> void:
	first_launch = true
	coins = RemoteConfig.num("coins_start")
	lives = RemoteConfig.num("lives_max")
	lives_ts = now()
	var start: Dictionary = RemoteConfig.value("boosters_start")
	for k in BOOSTERS:
		boosters[k] = int(start.get(k, 0))


func save_file() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("p", "level", level)
	cfg.set_value("p", "coins", coins)
	cfg.set_value("p", "lives", lives)
	cfg.set_value("p", "lives_ts", lives_ts)
	cfg.set_value("p", "infinite_until", infinite_until)
	cfg.set_value("p", "boosters", boosters)
	cfg.set_value("p", "remove_ads", remove_ads)
	cfg.set_value("p", "payer", payer)
	cfg.set_value("p", "purchases", purchases)
	cfg.set_value("p", "starter_seen_at", starter_seen_at)
	cfg.set_value("p", "offers_seen", offers_seen)
	cfg.set_value("p", "daily_last", daily_last)
	cfg.set_value("p", "daily_streak", daily_streak)
	cfg.set_value("p", "sessions", sessions)
	cfg.set_value("s", "sound", sound)
	cfg.set_value("s", "music", music)
	cfg.set_value("s", "notif_on", notif_on)
	cfg.set_value("s", "notif_asked", notif_asked)
	cfg.save(PATH)


# ---------------------------------------------------------------- vidas

func has_infinite_lives() -> bool:
	return infinite_until > now()


## Atualiza a recarga. Retorna segundos até a próxima vida (0 se cheio).
func tick_lives() -> float:
	var max_lives := RemoteConfig.num("lives_max")
	var regen := RemoteConfig.num("life_regen_min") * 60.0
	if lives >= max_lives:
		lives_ts = now()
		return 0.0
	var elapsed := now() - lives_ts
	while elapsed >= regen and lives < max_lives:
		lives += 1
		lives_ts += regen
		elapsed -= regen
	if lives >= max_lives:
		return 0.0
	return regen - elapsed


func can_play() -> bool:
	tick_lives()
	return lives > 0 or has_infinite_lives()


func lose_life() -> void:
	if has_infinite_lives():
		return
	tick_lives()
	if lives >= RemoteConfig.num("lives_max"):
		lives_ts = now()
	lives = maxi(lives - 1, 0)


func add_life(n := 1) -> void:
	lives = mini(lives + n, RemoteConfig.num("lives_max"))


# ---------------------------------------------------------------- recompensa diária

func daily_available() -> bool:
	return daily_last != today()


## Pega a recompensa do dia. Retorna o dicionário da recompensa.
func claim_daily() -> Dictionary:
	var days: Array = RemoteConfig.value("daily")
	var yesterday := Time.get_date_string_from_unix_time(int(now()) - 86400)
	daily_streak = daily_streak + 1 if daily_last == yesterday else 1
	daily_last = today()
	var reward: Dictionary = days[(daily_streak - 1) % days.size()]
	grant(reward)
	return reward


func daily_index() -> int:
	var days: Array = RemoteConfig.value("daily")
	var yesterday := Time.get_date_string_from_unix_time(int(now()) - 86400)
	var next := daily_streak + 1 if daily_last == yesterday else 1
	return (next - 1) % days.size()


## Aplica um pacote de itens: {"coins", "undo", "magnet", "space", "lives",
## "infinite_h", "remove_ads"}.
func grant(items: Dictionary) -> void:
	coins += int(items.get("coins", 0))
	for k in BOOSTERS:
		boosters[k] += int(items.get(k, 0))
	if items.has("lives"):
		add_life(int(items["lives"]))
	if items.has("infinite_h"):
		infinite_until = maxf(infinite_until, now()) + float(items["infinite_h"]) * 3600.0
	if items.get("remove_ads", false):
		remove_ads = true


func spend(amount: int) -> bool:
	if coins < amount:
		return false
	coins -= amount
	return true
