extends SceneTree

const Rules = preload("res://rules.gd")
var failed := 0

func check(ok: bool, name: String) -> void:
	if not ok:
		failed += 1
		printerr("FAIL: " + name)

func fresh() -> RefCounted:
	var r := Rules.new()
	r.new_round()
	r.wires.assign([true, true, false, false, false, false])
	return r

func _init() -> void:
	var r := fresh()
	r.cut_wire(2, 0)
	check(r.turn == 0, "safe self cut keeps turn")
	r.cut_wire(0, 0)
	check(r.lives[0] == 2 and r.turn == 1, "boom costs life and passes turn")
	r = fresh()
	r.cut_wire(2, 1)
	check(r.turn == 1, "forced safe cut passes turn")
	r = fresh()
	check(r.challenge(0, false, 0) == 0, "liar loses")
	check(r.challenge(0, true, 0) == 1, "wrong challenger loses")
	r = fresh()
	r.cut_wire(0, 0)
	r.cut_wire(1, 1)
	check(r.live_left() == 2 and not r.cut.has(true), "new round")
	r = fresh()
	r.use_double()
	r.cut_wire(0, 0)
	check(r.lives[0] == 1, "double cutter")
	r = fresh()
	check(r.use_tape(2) and r.turn == 1 and not r.can_cut(2), "tape locks")
	r.cut_wire(3, 1)
	check(r.taped == -1, "tape clears")
	_play_games()

# يلعب مباريات عشوائية على المشهد الحقيقي
func _play_games() -> void:
	var game = load("res://main.tscn").instantiate()
	game.wait = 0.001
	root.add_child(game)
	await process_frame
	var over := 0
	for step in 4000:
		await create_timer(0.003).timeout
		match game.state:
			game.PLAY:
				var i: int = game.r.uncut().pick_random()
				if randf() < 0.3:
					game.use_item(["lens", "tape", "double", "shuffle"].pick_random())
				elif game.r.can_cut(i):
					game.do_cut(i, randi() % 2)
			game.TAPE:
				game.tap_wire(game.r.uncut().pick_random())
			game.CLAIM:
				if game.peeked < 0:
					game.tap_wire(game.r.uncut().pick_random())
				else:
					game._claim(randf() < 0.5)
			game.ANSWER:
				game._answer(randf() < 0.5)
			game.OVER:
				over += 1
				game.restart()
		if over >= 20:
			break
	check(over >= 5, "games finish (%d)" % over)
	print("games: %d" % over)
	print("failed: %d" % failed)
	quit(failed)
