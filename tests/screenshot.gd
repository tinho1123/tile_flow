extends SceneTree
## Screenshots do jogo em /tmp/shots.
## Uso: xvfb-run godot --path . --rendering-driver opengl3 -s tests/screenshot.gd -- NIVEL

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var lv := 1 if args.is_empty() else int(args[0])
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.cfg"))
	root.size = Vector2i(720, 1280)
	var scene: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(5)
	scene._start(lv)
	await _frames(10)
	_shot("nivel%d_inicio" % lv)
	var order: Array = LevelGen.generate(lv)["order"]
	for i in mini(5, order.size()):
		var t: Dictionary = scene.model.tiles[order[i]]
		scene._tap_at(scene._tile_rect(t).get_center())
		await _frames(3)
	await _frames(40)
	_shot("nivel%d_jogando" % lv)
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
