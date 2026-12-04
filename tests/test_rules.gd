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
	# يتأكد أن الشاشة الرئيسية تتحمل بدون أخطاء
	check(load("res://main.gd").can_instantiate(), "main.gd compiles")
	print("failed: %d" % failed)
	quit(failed)
