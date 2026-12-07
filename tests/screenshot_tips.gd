extends SceneTree
## Screenshots do tutorial (nível 1) e dos obstáculos (nível 16) em /tmp/shots.

func _init() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save.cfg"))
	root.size = Vector2i(720, 1280)
	var scene: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(90)
	_shot("t1_tutorial")
	var board: Board3D = scene.board
	var order: Array = LevelGen.generate(1)["order"]
	var top := board.tile_position(order[0]) + Vector3(0, board._tile_h, 0)
	scene.tap_screen(board.camera.unproject_position(top))
	await _frames(30)
	_shot("t2_esteira")
	scene.save.starter_seen_at = SaveData.now()
	scene._start(16)
	await _frames(90)
	_shot("t3_obstaculos")
	scene.tut.clear()
	order = LevelGen.generate(16)["order"]
	var n := 0
	for id in order:
		if n >= 22:
			break
		if scene.model.tappable(id) and scene.model.occupied() < scene.model.capacity:
			top = board.tile_position(id) + Vector3(0, board._tile_h, 0)
			scene.tap_screen(board.camera.unproject_position(top))
			n += 1
			await _frames(5)
	await _frames(150)
	_shot("t4_jogando")
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
