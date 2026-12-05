extends SceneTree

func _init() -> void:
	var game = load("res://main.tscn").instantiate()
	game.wait = 0.2
	root.add_child(game)
	await _shot("1-start")
	while game.state != game.PLAY:
		await process_frame
	game.use_item("lens")
	game.tap_wire(2)
	await _shot("2-lens")
	game._claim(false)
	game.state = game.PLAY
	var i: int = game.r.uncut().filter(func(w): return not game.r.wires[w])[0]
	game.wait = 30.0
	game.do_cut(i, 0)
	await _shot("3-cut")
	game.wait = 0.5
	game._enemy_turn()
	await _shot("4-enemy")
	game.restart()
	game._intro()
	await create_timer(3.2).timeout
	await _shot("0-intro")
	quit()

func _shot(name: String) -> void:
	await create_timer(1.0).timeout
	root.get_texture().get_image().save_png("res://shots/%s.png" % name)
