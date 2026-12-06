extends SceneTree
## Screenshots do jogo em /tmp/shots.
## Uso: xvfb-run godot --path . --rendering-driver opengl3 -s tests/screenshot.gd -- NIVEL [ALTURA]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var lv := 1 if args.is_empty() else int(args[0])
	var h := 1280 if args.size() < 2 else int(args[1])
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.cfg"))
	root.size = Vector2i(720, h)
	var scene: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(5)
	scene._start(lv)
	await _frames(6)
	_shot("n%d_a_caindo" % lv)
	await _frames(50)
	_shot("n%d_b_inicio" % lv)
	var order: Array = LevelGen.generate(lv)["order"]
	var board: Board3D = scene.board
	for i in mini(7, order.size()):
		var id: int = order[i]
		var top := board.tile_position(id) + Vector3(0, board._tile_h, 0)
		scene.tap_screen(board.camera.unproject_position(top))
		await _frames(4)
	await _frames(8)
	_shot("n%d_c_voando" % lv)
	await _frames(70)
	_shot("n%d_d_jogando" % lv)
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
