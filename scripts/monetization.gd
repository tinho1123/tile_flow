class_name Monetization
extends CanvasLayer
## Anúncios, compras e a política de quando mostrar anúncios.
##
## Por enquanto tudo é SIMULADO: o "anúncio" é uma tela de teste e a compra é
## uma confirmação. Quando houver contas no AdMob e no Google Play Console,
## só as funções marcadas com [REAL] precisam trocar pelo plugin de verdade;
## o resto do jogo continua igual.

signal purchased(sku: String)

const SIMULATED := true

## Catálogo da loja. "items" vai para SaveData.grant().
const CATALOG := {
	"starter_pack": {"title": "Pacote inicial", "price": "R$ 9,90", "items": {"coins": 500, "undo": 3, "magnet": 2, "space": 2, "remove_ads": true}, "once": true},
	"remove_ads": {"title": "Sem anúncios", "price": "R$ 19,90", "items": {"remove_ads": true}, "once": true},
	"coins_s": {"title": "400 moedas", "price": "R$ 4,90", "items": {"coins": 400}},
	"coins_m": {"title": "1.500 moedas", "price": "R$ 14,90", "items": {"coins": 1500}, "tag": "Melhor valor"},
	"coins_l": {"title": "3.500 moedas", "price": "R$ 29,90", "items": {"coins": 3500}},
	"boosters": {"title": "Kit de boosters", "price": "R$ 9,90", "items": {"undo": 5, "magnet": 3, "space": 3}},
	"infinite_2h": {"title": "Vidas infinitas 2h", "price": "R$ 6,90", "items": {"infinite_h": 2}},
}

var save: SaveData
var sfx: Sfx
var _last_interstitial := 0.0
var _session_start := 0.0
var _overlay: Control


func _ready() -> void:
	layer = 50
	_session_start = SaveData.now()
	_last_interstitial = _session_start


# ---------------------------------------------------------------- política

## Pode mostrar um anúncio obrigatório agora? Regras pensadas para não
## espantar jogadores (todas ajustáveis pelo RemoteConfig).
func can_show_interstitial(level: int, won: bool) -> bool:
	if save.remove_ads or save.payer:
		return false
	if level < RemoteConfig.num("interstitial_min_level"):
		return false
	if not won and not bool(RemoteConfig.value("interstitial_after_loss")):
		return false
	if save.sessions <= 1 and not bool(RemoteConfig.value("interstitial_first_session")):
		return false
	return SaveData.now() - _last_interstitial >= RemoteConfig.num("interstitial_interval_s")


func starter_pack_active() -> bool:
	if save.purchases.has("starter_pack"):
		return false
	if save.starter_seen_at <= 0.0:
		return false
	return SaveData.now() - save.starter_seen_at < RemoteConfig.num("starter_pack_hours") * 3600.0


func starter_pack_should_open(level: int) -> bool:
	return save.starter_seen_at <= 0.0 and not save.purchases.has("starter_pack") \
		and level >= RemoteConfig.num("starter_pack_min_level") \
		and level <= RemoteConfig.num("starter_pack_max_level")


func starter_pack_left() -> String:
	var left := int(RemoteConfig.num("starter_pack_hours") * 3600.0 - (SaveData.now() - save.starter_seen_at))
	return "%dh %02dmin" % [left / 3600, (left % 3600) / 60]


# ---------------------------------------------------------------- anúncios

## Vídeo com recompensa. `done(ok)` recebe true se o jogador assistiu até o fim.
func show_rewarded(placement: String, done: Callable) -> void:
	log_event("rewarded_start", {"placement": placement})
	# [REAL] Trocar por AdMob rewarded.
	_fake_ad("Vídeo de teste", 3, true, func(ok: bool) -> void:
		log_event("rewarded_end", {"placement": placement, "ok": ok})
		done.call(ok))


func show_interstitial(done: Callable) -> void:
	_last_interstitial = SaveData.now()
	log_event("interstitial", {})
	# [REAL] Trocar por AdMob interstitial.
	_fake_ad("Anúncio de teste", 2, false, func(_ok: bool) -> void: done.call())


# ---------------------------------------------------------------- compras

func buy(sku: String, done: Callable) -> void:
	var item: Dictionary = CATALOG[sku]
	log_event("purchase_start", {"sku": sku})
	# [REAL] Trocar por Google Play Billing; conceder só após confirmação da loja.
	_fake_purchase(item, func(ok: bool) -> void:
		if ok:
			save.grant(item["items"])
			save.payer = true
			if not save.purchases.has(sku):
				save.purchases.append(sku)
			save.save_file()
			purchased.emit(sku)
			log_event("purchase_done", {"sku": sku})
		done.call(ok))


func owned(sku: String) -> bool:
	return save.purchases.has(sku)


func log_event(name: String, params: Dictionary) -> void:
	# [REAL] Trocar por Firebase Analytics.
	print("[evento] ", name, " ", params)


# ---------------------------------------------------------------- simulação

func _fake_ad(title: String, seconds: int, reward: bool, done: Callable) -> void:
	var root := _make_overlay(Color(0.02, 0.02, 0.04, 0.96))
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(cc)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 26)
	cc.add_child(vb)
	var t := _text(title, 44, Color.WHITE)
	vb.add_child(t)
	var sub := _text("(simulado — aqui entrará o AdMob)", 22, Color(1, 1, 1, 0.55))
	vb.add_child(sub)
	var count := _text(str(seconds), 90, Color(1, 0.82, 0.35))
	vb.add_child(count)
	var btn := UiKit.candy_button("Fechar", Color(0.4, 0.4, 0.5), Vector2(260, 80), 30, sfx)
	btn.visible = false
	vb.add_child(btn)
	var left := [seconds]
	var timer := Timer.new()
	timer.wait_time = 1.0
	root.add_child(timer)
	timer.timeout.connect(func() -> void:
		left[0] -= 1
		count.text = str(maxi(left[0], 0))
		if left[0] <= 0:
			timer.stop()
			count.text = "Recompensa liberada!" if reward else "Fim"
			count.add_theme_font_size_override("font_size", 40)
			btn.visible = true)
	timer.start()
	btn.pressed.connect(func() -> void:
		_close_overlay()
		done.call(true))


func _fake_purchase(item: Dictionary, done: Callable) -> void:
	var root := _make_overlay(Color(0, 0, 0, 0.7))
	var panel := UiKit.panel()
	UiKit.center_panel(panel, root)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 20)
	panel.add_child(vb)
	vb.add_child(_text("Compra simulada", 38, Color(1, 0.82, 0.35)))
	var desc := _text("%s por %s\n(aqui entrará o Google Play)" % [item["title"], item["price"]], 26, Color.WHITE)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)
	var ok := UiKit.candy_button("Comprar", Color(0.3, 0.8, 0.4), Vector2(0, 80), 32, sfx)
	vb.add_child(ok)
	var cancel := UiKit.candy_button("Cancelar", Color(0.45, 0.4, 0.55), Vector2(0, 66), 26, sfx)
	vb.add_child(cancel)
	ok.pressed.connect(func() -> void:
		_close_overlay()
		done.call(true))
	cancel.pressed.connect(func() -> void:
		_close_overlay()
		done.call(false))


func _make_overlay(bg: Color) -> Control:
	_close_overlay()
	var root := ColorRect.new()
	root.color = bg
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	_overlay = root
	return root


func _close_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null


func _text(t: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l
