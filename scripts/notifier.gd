class_name Notifier
extends Node
## Notificações locais (issue #10). Quando o jogador sai do jogo, agenda:
## - "Vidas cheias!" no momento em que a recarga termina;
## - "Presente do dia" às 19h (hoje, se ainda não pegou; senão amanhã);
## - um lembrete depois de 3 dias sem jogar.
## Ao voltar para o jogo, tudo é cancelado. Fora do Android (editor, testes)
## não faz nada.

signal permission_changed(granted: bool)
signal initialized

const SINGLETON := "NotificationSchedulerPlugin"
const CHANNEL_ID := "sugar_loop"
const ICON := "ic_sugar_notification"
const ID_LIVES := 1
const ID_DAILY := 2
const ID_COMEBACK := 3
const DAILY_HOUR := 19
const COMEBACK_DAYS := 3

var save: SaveData
var _scheduler: Node = null
var _ready_ok := false


func _ready() -> void:
	if not Engine.has_singleton(SINGLETON):
		return
	_scheduler = load("res://addons/NotificationSchedulerPlugin/NotificationScheduler.gd").new()
	add_child(_scheduler)
	_scheduler.initialization_completed.connect(_on_initialized)
	_scheduler.post_notifications_permission_granted.connect(func(_p: String) -> void: permission_changed.emit(true))
	_scheduler.post_notifications_permission_denied.connect(func(_p: String) -> void: permission_changed.emit(false))
	_scheduler.initialize()


func _on_initialized() -> void:
	var channel = load("res://addons/NotificationSchedulerPlugin/model/NotificationChannel.gd").new()
	channel.set_id(CHANNEL_ID).set_name("Sugar Loop").set_description("Vidas cheias e presentes do dia")
	channel.set_importance(3)  # DEFAULT
	_scheduler.create_notification_channel(channel)
	_ready_ok = true
	cancel_all()
	initialized.emit()


func available() -> bool:
	return _ready_ok


func has_permission() -> bool:
	return _ready_ok and _scheduler.has_post_notifications_permission()


func request_permission() -> void:
	if _ready_ok:
		_scheduler.request_post_notifications_permission()


func open_app_settings() -> void:
	if _ready_ok:
		_scheduler.open_app_info_settings()


func cancel_all() -> void:
	if not _ready_ok:
		return
	for id in [ID_LIVES, ID_DAILY, ID_COMEBACK]:
		_scheduler.cancel(id)


func schedule_all() -> void:
	if not _ready_ok or not save.notif_on:
		return
	cancel_all()
	var data_script = load("res://addons/NotificationSchedulerPlugin/model/NotificationData.gd")
	for n in Notifier.plan(save, Time.get_datetime_dict_from_system()):
		var d = data_script.new()
		d.set_id(n["id"]).set_channel_id(CHANNEL_ID).set_title(n["title"]).set_content(n["body"])
		d.set_small_icon_name(ICON).set_delay(n["delay"]).set_restart_app_option()
		_scheduler.schedule(d)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_FOCUS_OUT:
			schedule_all()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			cancel_all()


## O que agendar agora. Função pura (testável): `local` é a data/hora local
## como em Time.get_datetime_dict_from_system(). Atraso em segundos.
static func plan(s: SaveData, local: Dictionary) -> Array:
	var out: Array = []
	var max_lives := RemoteConfig.num("lives_max")
	var regen := RemoteConfig.num("life_regen_min") * 60.0
	var wait := s.tick_lives()
	if s.lives < max_lives and not s.has_infinite_lives():
		var full := wait + (max_lives - s.lives - 1) * regen
		out.append({"id": ID_LIVES, "delay": maxi(60, int(ceil(full))),
			"title": "Vidas cheias!", "body": "Suas %d vidas estão prontas. Bora adoçar uns níveis?" % max_lives})
	var now_s := int(local["hour"]) * 3600 + int(local["minute"]) * 60 + int(local["second"])
	var target := DAILY_HOUR * 3600
	var daily_delay := target - now_s
	if not s.daily_available() or daily_delay <= 60:
		daily_delay += 86400
	out.append({"id": ID_DAILY, "delay": daily_delay,
		"title": "Seu presente do dia chegou!", "body": "Abra o Sugar Loop e pegue suas moedas e boosters de hoje."})
	out.append({"id": ID_COMEBACK, "delay": COMEBACK_DAYS * 86400 + (target - now_s),
		"title": "Sentimos sua falta!", "body": "A imagem do capítulo está esperando os seus doces."})
	return out
