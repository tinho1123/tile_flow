extends SceneTree
## Screenshots do jogo e das telas em /tmp/shots.
## Uso: xvfb-run godot --path . --rendering-driver opengl3 -s tests/screenshot.gd -- NIVEL

var scene: Control


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var lv := 1 if args.is_empty() else int(args[0])
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.cfg"))
	root.size = Vector2i(720, 1280)
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(20)
	_shot("01_diario")
	scene._close_modal()
	scene._start(lv)
	await _frames(60)
	_shot("02_inicio")
	var order: Array = LevelGen.generate(lv)["order"]
	var board: Board3D = scene.board
	for i in mini(6, order.size()):
		var id: int = order[i]
		var top := board.tile_position(id) + Vector3(0, board._tile_h, 0)
		scene.tap_screen(board.camera.unproject_position(top))
		await _frames(4)
	await _frames(80)
	_shot("03_jogando")
	scene._use_booster("magnet")
	await _frames(12)
	_shot("04_ima")
	await _frames(40)
	scene._show_lose()
	await _frames(20)
	_shot("05_derrota")
	scene.level_coins = 20
	scene._show_win()
	await _frames(20)
	_shot("06_vitoria")
	scene._show_shop()
	await _frames(20)
	_shot("07_loja")
	scene.save.starter_seen_at = 0.0
	scene.level = 12
	scene._close_modal()
	scene._maybe_offer()
	await _frames(20)
	_shot("08_oferta")
	scene.save.boosters["space"] = 0
	scene.save.coins = 0
	scene._close_modal()
	scene._use_booster("space")
	await _frames(20)
	_shot("09_sem_moedas")
	scene._close_modal()
	scene.save.lives = 0
	scene.save.lives_ts = SaveData.now()
	scene._show_no_lives()
	await _frames(20)
	_shot("10_sem_vidas")
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
