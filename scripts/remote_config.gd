class_name RemoteConfig
extends RefCounted
## Parâmetros de economia e anúncios. Os padrões ficam aqui; valores em
## user://remote_config.json (no futuro, vindos do Firebase Remote Config)
## sobrescrevem, para ajustar o jogo sem publicar nova versão.

const DEFAULTS := {
	# Anúncios obrigatórios (interstitial) — regras anti-desinstalação.
	"interstitial_min_level": 15,
	"interstitial_interval_s": 210,
	"interstitial_first_session": false,
	"interstitial_after_loss": false,
	# Economia.
	"coins_per_win": 20,
	"coins_hard_bonus": 30,
	"coins_start": 200,
	"continue_coin_cost": 120,
	"cost_undo": 60,
	"cost_magnet": 150,
	"cost_space": 100,
	"boosters_start": {"undo": 2, "magnet": 1, "space": 1},
	# Vidas.
	"lives_max": 5,
	"life_regen_min": 20,
	# Ofertas.
	"starter_pack_min_level": 10,
	"starter_pack_max_level": 20,
	"starter_pack_hours": 48,
	"remove_ads_offer_level": 18,
	# Recompensa diária (7 dias, repete).
	"daily": [
		{"coins": 30},
		{"coins": 40, "undo": 1},
		{"coins": 50},
		{"coins": 60, "space": 1},
		{"coins": 80},
		{"coins": 100, "undo": 2},
		{"coins": 150, "magnet": 1},
	],
}

static var _values := {}


static func load_overrides() -> void:
	_values = DEFAULTS.duplicate(true)
	var path := "user://remote_config.json"
	if not FileAccess.file_exists(path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		for k in parsed:
			_values[k] = parsed[k]


static func value(key: String):
	if _values.is_empty():
		load_overrides()
	return _values.get(key, DEFAULTS.get(key))


static func num(key: String) -> int:
	return int(value(key))
