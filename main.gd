extends Control

const Rules = preload("res://rules.gd")
const BG = Color("0B1014")
const RUST = Color("4A3426")
const LAMP = Color("F29F3D")
const DANGER = Color("E5342B")
const BONE = Color("D9D0BA")
const WIRE_COLORS = ["E5342B", "F2C14B", "3FA7D6", "6BBF59", "E8E2D0", "9B6BD3"]

var r := Rules.new()
var selected := -1
var peeked := -1
var known := {}  # أسلاك انكشفت للجميع
var busy := false
var status: Label
var info: Label
var wire_buttons: Array[Button] = []
var actions: VBoxContainer

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 30
	box.offset_right = -30
	box.offset_top = 80
	box.offset_bottom = -40
	box.add_theme_constant_override("separation", 20)
	add_child(box)
	info = _label(box, 34, LAMP)
	status = _label(box, 32, BONE)
	status.custom_minimum_size.y = 150
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(row)
	for i in 6:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 40)
		b.pressed.connect(_select.bind(i))
		row.add_child(b)
		wire_buttons.append(b)
	actions = VBoxContainer.new()
	actions.custom_minimum_size.y = 360
	box.add_child(actions)
	_restart()

func _label(parent: Node, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

func _style(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(10)
	return s

func _action(text: String, callback: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 100
	b.add_theme_font_size_override("font_size", 34)
	b.add_theme_stylebox_override("normal", _style(RUST))
	b.pressed.connect(callback)
	actions.add_child(b)

func _clear_actions() -> void:
	for c in actions.get_children():
		actions.remove_child(c)
		c.queue_free()

func _restart() -> void:
	r = Rules.new()
	r.new_round()
	_reset_marks()
	busy = false
	status.text = "دورك. اختار سلك"
	_refresh()

func _reset_marks() -> void:
	selected = -1
	peeked = -1
	known.clear()

func _refresh() -> void:
	info.text = "أرواحك: %d    الخصم: %d\nأسلاك مفخخة: %d" % [r.lives[0], r.lives[1], r.live_left()]
	for i in 6:
		var b := wire_buttons[i]
		var color := Color(WIRE_COLORS[i])
		if r.cut[i]:
			color = Color("222222")
		b.disabled = r.cut[i] or busy
		b.text = "✂" if r.cut[i] else ("💣" if known.get(i, false) else ("✓" if known.has(i) else ""))
		var s := _style(color)
		if i == selected:
			s.set_border_width_all(10)
			s.border_color = BONE
		for state in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(state, s)
		b.add_theme_color_override("font_color", BG)
	_clear_actions()
	if r.winner() >= 0:
		status.text = "فزت!" if r.winner() == 0 else "خسرت!"
		_action("العب من جديد", _restart)
	elif not busy and selected >= 0:
		_action("قص السلك بنفسك", _player_cut.bind(0))
		_action("اجبر الخصم يقصه", _player_cut.bind(1))
		if peeked < 0:
			_action("🔍 شوف السلك سراً (مرة في الدور)", _peek)

func _select(i: int) -> void:
	selected = i
	_refresh()

func _do_cut(i: int, cutter: int) -> void:
	var before := r.wires.duplicate()
	var boom := r.cut_wire(i, cutter)
	status.text = ("انت" if cutter == 0 else "الخصم") + (" قص... انفجار! 💥" if boom else " قص... سليم")
	if r.live_left() == 2 and not r.cut.has(true) and before != []:
		_reset_marks()
		status.text += "\nجولة جديدة"
	selected = -1

func _player_cut(cutter: int) -> void:
	_do_cut(selected, cutter)
	peeked = -1
	_after_move()

func _after_move() -> void:
	busy = r.turn == 1 and r.winner() < 0
	_refresh()
	if busy:
		await get_tree().create_timer(1.8).timeout
		_enemy_turn()

func _peek() -> void:
	peeked = selected
	busy = true
	_refresh()
	status.text = "السلك " + ("مفخخ 💣" if r.wires[peeked] else "سليم ✓") + "\nشن تقول للخصم؟"
	_action("قوله: سليم", _claim.bind(false))
	_action("قوله: مفخخ", _claim.bind(true))

func _claim(says_live: bool) -> void:
	busy = false
	# الخصم يكذبك أحياناً
	if randf() < 0.35:
		var loser := r.challenge(peeked, says_live, 0)
		known[peeked] = r.wires[peeked]
		status.text = "الخصم كذبك! " + ("انكشفت، خسرت روح" if loser == 0 else "طلعت صادق، هو خسر روح")
	else:
		status.text = "الخصم صدقك. كمل دورك"
	_refresh()

func _enemy_turn() -> void:
	var options: Array[int] = []
	for i in 6:
		if not r.cut[i]:
			options.append(i)
	# يستعمل المعلومات المكشوفة فقط، بدون غش
	var pick: int = options.pick_random()
	var target := 1 if randf() < 0.5 else 0
	for i in options:
		if known.has(i):
			pick = i
			target = 0 if known[i] else 1
			break
	_do_cut(pick, target)
	_after_move()
