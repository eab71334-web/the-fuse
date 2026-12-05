extends Node3D

const Rules = preload("res://rules.gd")
const LAMP = Color("F29F3D")
const DANGER = Color("E5342B")
const BONE = Color("D9D0BA")
const WIRE_COLORS = ["E5342B", "F2C14B", "3FA7D6", "6BBF59", "E8E2D0", "9B6BD3"]
const ITEM_NAMES = {"lens": "العدسة", "tape": "الشريط", "double": "مقص مزدوج", "shuffle": "الخلط"}

enum {IDLE, PLAY, TAPE, CLAIM, ANSWER, OVER}

var r := Rules.new()
var state := IDLE
var wait := 1.6          # مهلة الخصم، الاختبار يخليها صغيرة
var known := {}          # أسلاك انكشفت للجميع
var my_peek := {}
var enemy_peek := {}
var peeked := -1
var claim_says := false
var used_lens := false
var seen_round := 0
var game_id := 0

var cam: Camera3D
var wire_nodes: Array = []  # [نصف علوي، نصف سفلي]
var marks: Array[Label3D] = []
var items := {}
var yes_lamp: Node3D
var no_lamp: Node3D
var timer_label: Label3D
var hud: Label
var message: Label
var sounds := {}
var press := Vector2.ZERO
var shake := 0.0
var time := 0.0

func _ready() -> void:
	_build_room()
	_build_bomb()
	_build_items()
	_build_ui()
	for n in ["cut", "tick", "boom"]:
		var path := "res://sounds/%s.mp3" % n
		if ResourceLoader.exists(path):
			var p := AudioStreamPlayer.new()
			p.stream = load(path)
			add_child(p)
			sounds[n] = p
	if sounds.has("tick"):
		sounds.tick.stream.loop = true
		sounds.tick.volume_db = -8
		sounds.tick.play()
	restart()

func _mat(color: Color, metal := 0.0, rough := 0.8, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m

# خشونة المعدن والصدأ
func _grain(m: StandardMaterial3D) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.45, 0.45, 0.45))
	ramp.set_color(1, Color(1, 1, 1))
	tex.color_ramp = ramp
	m.albedo_texture = tex
	m.uv1_triplanar = true
	return m

func _mesh(mesh: Mesh, pos: Vector3, mat: Material, parent: Node = self) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.position = pos
	n.material_override = mat
	parent.add_child(n)
	return n

func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node = self) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _mesh(m, pos, mat, parent)

func _cyl(radius: float, height: float, pos: Vector3, mat: Material, parent: Node = self) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	return _mesh(m, pos, mat, parent)

func _text3d(text: String, pos: Vector3, size: int, color: Color, parent: Node = self) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.font_size = size
	l.pixel_size = 0.005
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	parent.add_child(l)
	return l

func _build_room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0B1014")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("3A6070")
	env.ambient_light_energy = 1.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 48
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 7.2, 5.4), Vector3(0, 0, -0.2))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 3.5, 0)
	lamp.light_color = LAMP
	lamp.light_energy = 4.0
	lamp.omni_range = 13
	# ضوء بارد على وش الخصم وضوء تعبئة من جهة اللاعب
	var rim := OmniLight3D.new()
	rim.position = Vector3(1.6, 2.8, -3.0)
	rim.light_color = Color("7FB8D0")
	rim.light_energy = 2.5
	rim.omni_range = 5
	add_child(rim)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-50, 25, 0)
	fill.light_color = BONE
	fill.light_energy = 0.5
	add_child(fill)
	lamp.shadow_enabled = true
	add_child(lamp)
	_box(Vector3(6.4, 0.3, 9), Vector3(0, -0.15, 0), _grain(_mat(Color("4A3426"), 0.5, 0.65)))
	_box(Vector3(20, 8, 0.3), Vector3(0, 1, -6), _grain(_mat(Color("16323A"))))
	# الخصم: جسم ضايع في الظلام، قناع، ويدين على الطاولة
	_box(Vector3(2.4, 1.8, 0.7), Vector3(0, 0.4, -5.1), _mat(Color("10161A")))
	_model("mask", Vector3(0, 1.9, -4.5), 1.9, Vector3.ZERO)
	for side in [-1.0, 1.0]:
		var hand := _model("glove", Vector3(side * 1.7, 0.25, -3.4), 1.1, Vector3.ZERO)
		hand.scale.x = -side
		_tint(hand, Color(0.3, 0.28, 0.26))

# يحمل مجسم، يوسطه، ويخلي أكبر بعد فيه = size
func _model(id: String, pos: Vector3, size: float, rot: Vector3, parent: Node = self) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	var turned := Node3D.new()
	turned.rotation_degrees = rot
	holder.add_child(turned)
	var inner: Node3D = load("res://models/%s.glb" % id).instantiate()
	turned.add_child(inner)
	var box := _bounds(inner, Transform3D.IDENTITY)
	var k := size / maxf(box.get_longest_axis_size(), 0.0001)
	inner.scale *= k
	inner.position = (inner.position - box.get_center()) * k
	print("model %s bounds %s" % [id, box.size])
	return holder

func _bounds(node: Node, xform: Transform3D) -> AABB:
	if node is Node3D:
		xform = xform * node.transform
	var out := AABB()
	if node is MeshInstance3D:
		out = xform * node.get_aabb()
	for child in node.get_children():
		var b := _bounds(child, xform)
		if b.size != Vector3.ZERO:
			out = b if out.size == Vector3.ZERO else out.merge(b)
	return out

func _tint(node: Node, color: Color) -> void:
	if node is MeshInstance3D:
		for i in node.mesh.get_surface_count():
			var m: Material = node.mesh.surface_get_material(i)
			if m is BaseMaterial3D:
				var copy: BaseMaterial3D = m.duplicate()
				copy.albedo_color = color
				node.set_surface_override_material(i, copy)
	for child in node.get_children():
		_tint(child, color)

func _build_bomb() -> void:
	var steel := _grain(_mat(Color("4A5240"), 0.7, 0.45))
	_box(Vector3(4.6, 0.6, 1.1), Vector3(0, 0.3, -1.7), steel)
	_box(Vector3(4.6, 0.5, 0.7), Vector3(0, 0.25, 1.5), steel)
	_box(Vector3(1.8, 0.08, 0.7), Vector3(0, 0.64, -1.7), _mat(Color("050505"), 0.0, 0.2))
	timer_label = _text3d("00:60", Vector3(0, 0.85, -1.7), 110, DANGER)
	_model("bomb", Vector3(0, 0.9, -2.2), 4.4, Vector3.ZERO)
	for i in 6:
		var x := -1.75 + i * 0.7
		var mat := _mat(Color(WIRE_COLORS[i]), 0.0, 0.35, 0.15)
		var halves := []
		for side in [-1, 1]:
			var pivot := Node3D.new()
			pivot.position = Vector3(x, 0.55, -1.15 if side < 0 else 1.15)
			add_child(pivot)
			_cyl(0.1, 1.2, Vector3(0, 0, -side * 0.575), mat, pivot).rotation.x = PI / 2
			_cyl(0.15, 0.2, Vector3.ZERO, _mat(Color("999999"), 0.9, 0.3), pivot)
			halves.append(pivot)
		wire_nodes.append(halves)
		marks.append(_text3d("", Vector3(x, 0.9, 1.5), 40, BONE))

func _item(id: String, pos: Vector3) -> void:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	var metal := _grain(_mat(Color("8C8C88"), 0.9, 0.3))
	match id:
		"lens":
			_model("lens", Vector3.ZERO, 1.0, Vector3.ZERO, n)
		"tape":
			var roll := TorusMesh.new()
			roll.inner_radius = 0.14
			roll.outer_radius = 0.33
			_mesh(roll, Vector3.ZERO, _mat(Color("1F5F8B")), n)
		"double":
			_model("cutter", Vector3.ZERO, 1.0, Vector3.ZERO, n)
		"shuffle":
			_box(Vector3(0.45, 0.45, 0.45), Vector3(0, 0.1, 0), _mat(Color("D9D0BA")), n).rotation.y = 0.6
	_text3d(ITEM_NAMES[id], Vector3(0, 0.25, 0.6), 48, BONE, n)
	items[id] = n

func _lamp_button(color: Color, pos: Vector3, text: String) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	_cyl(0.5, 0.2, Vector3.ZERO, _grain(_mat(Color("333333"), 0.9, 0.4)), n)
	var dome := SphereMesh.new()
	dome.radius = 0.36
	dome.height = 0.5
	_mesh(dome, Vector3(0, 0.15, 0), _mat(color, 0.1, 0.15, 1.2), n)
	_text3d(text, Vector3(0, 0.1, 0.8), 48, BONE, n).name = "Text"
	n.visible = false
	return n

func _build_items() -> void:
	var x := -1.8
	for id in ITEM_NAMES:
		_item(id, Vector3(x, 0.15, 2.75))
		x += 1.2
	yes_lamp = _lamp_button(Color("6BBF59"), Vector3(-1.3, 0.1, 3.9), "")
	no_lamp = _lamp_button(DANGER, Vector3(1.3, 0.1, 3.9), "")

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	for top in [true, false]:
		var l := Label.new()
		l.set_anchors_preset(Control.PRESET_TOP_WIDE)
		l.offset_top = 50 if top else 150
		l.offset_left = 20
		l.offset_right = -20
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size", 34 if top else 30)
		l.add_theme_color_override("font_color", LAMP if top else BONE)
		layer.add_child(l)
		if top:
			hud = l
		else:
			message = l

	# رخصة CC BY تطلب ذكر أصحاب المجسمات داخل اللعبة
	var credit := Label.new()
	credit.text = "3D (CC BY 4.0, modified): Time Bomb - barism09 | Garden Scissors - Luna_Vanhaezebrouck\nMagnifying Glass - re1monsen | Gas Mask - csheffield | Military gloves - Karnaval\nsketchfab.com - creativecommons.org/licenses/by/4.0"
	credit.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	credit.offset_top = -70
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credit.add_theme_font_size_override("font_size", 14)
	credit.modulate = Color(1, 1, 1, 0.5)
	layer.add_child(credit)

func _say(text: String) -> void:
	message.text = text

func _play(n: String) -> void:
	if sounds.has(n):
		sounds[n].play()

func restart() -> void:
	game_id += 1
	r = Rules.new()
	r.new_round()
	seen_round = 0
	_check_round()
	_begin_player()
	_say("اسحب بالعرض على سلك باش تقصه\nاسحبه لفوق باش تجبر الخصم")

func _check_round() -> void:
	if seen_round != r.round_no:
		seen_round = r.round_no
		known.clear()
		my_peek.clear()
		enemy_peek.clear()

func _lamps(yes_text: String, no_text: String) -> void:
	yes_lamp.visible = yes_text != ""
	no_lamp.visible = no_text != ""
	yes_lamp.get_node("Text").text = yes_text
	no_lamp.get_node("Text").text = no_text

func _refresh() -> void:
	hud.text = "أرواحك: %d    الخصم: %d\nمفخخ: %d" % [maxi(r.lives[0], 0), maxi(r.lives[1], 0), r.live_left()]
	for i in 6:
		for k in 2:
			wire_nodes[i][k].rotation.x = (0.45 if k == 0 else -0.45) if r.cut[i] else 0.0
		var text := ""
		if not r.cut[i]:
			if i == r.taped:
				text = "🔒"
			elif known.has(i):
				text = "💣" if known[i] else "✓"
			elif my_peek.has(i):
				text = "💣؟" if my_peek[i] else "✓؟"
		marks[i].text = text
	for id in items:
		items[id].visible = not used_lens if id == "lens" else r.items[0][id]

func _game_over() -> bool:
	if r.winner() < 0:
		return false
	state = OVER
	_say("فزت!" if r.winner() == 0 else "خسرت!")
	_lamps("العب من جديد", "")
	_refresh()
	return true

func _begin_player() -> void:
	if _game_over():
		return
	state = PLAY
	used_lens = false
	if r.taped >= 0 and r.uncut() == [r.taped]:
		r.taped = -1
	_lamps("", "")
	_refresh()

func _pause() -> bool:
	var id := game_id
	await get_tree().create_timer(wait).timeout
	return id == game_id

func _continue() -> void:
	if _game_over():
		return
	if r.turn == 0:
		_begin_player()
	else:
		_enemy_turn()

func do_cut(i: int, cutter: int) -> void:
	state = IDLE
	_lamps("", "")
	var who := "انت" if cutter == 0 else "الخصم"
	var round_before := r.round_no
	_play("cut")
	var boom := r.cut_wire(i, cutter)
	_say(who + (" قص... انفجار! 💥" if boom else " قص... سليم"))
	if boom:
		_play("boom")
		shake = 0.5
		Input.vibrate_handheld(400)
	if r.round_no != round_before:
		message.text += "\nجولة جديدة"
	_check_round()
	_refresh()
	if await _pause():
		_continue()

func _enemy_turn() -> void:
	state = IDLE
	_refresh()
	if r.taped >= 0 and r.uncut() == [r.taped]:
		r.taped = -1
	var options := r.uncut().filter(func(i): return r.can_cut(i))
	# الخصم يشوف سلك بعدسته ويقول عليه، وساعات يكذب
	if enemy_peek.is_empty() and randf() < 0.6:
		peeked = options.pick_random()
		enemy_peek[peeked] = r.wires[peeked]
		claim_says = r.wires[peeked] != (randf() < 0.4)
		marks[peeked].text = "؟"
		_say("الخصم شاف السلك اللي عليه ؟\nويقول: " + ("مفخخ" if claim_says else "سليم"))
		state = ANSWER
		_lamps("نصدقك", "كذاب!")
		return
	if await _pause():
		_enemy_cut()

func _enemy_cut() -> void:
	var options := r.uncut().filter(func(i): return r.can_cut(i))
	# يستعمل اللي يعرفه بس، بدون غش
	var info := enemy_peek.duplicate()
	info.merge(known, true)
	var pick: int = options.pick_random()
	var target := 1 if randf() < 0.5 else 0
	for i in options:
		if info.has(i):
			pick = i
			target = 0 if info[i] else 1
			break
	if randf() < 0.2 and r.use_double():
		_say("الخصم جهز المقص المزدوج")
	do_cut(pick, target)

func _answer(believe: bool) -> void:
	state = IDLE
	_lamps("", "")
	if believe:
		_say("صدقته...")
	else:
		var loser := r.challenge(peeked, claim_says, 1)
		known[peeked] = r.wires[peeked]
		_say("كان يكذب! خسر روح" if loser == 1 else "كان صادق، خسرت روح")
	_refresh()
	if await _pause() and not _game_over():
		_enemy_cut()

func _claim(says_live: bool) -> void:
	state = IDLE
	_lamps("", "")
	if randf() < 0.35:
		var loser := r.challenge(peeked, says_live, 0)
		known[peeked] = r.wires[peeked]
		_say("الخصم كذبك! " + ("انكشفت وخسرت روح" if loser == 0 else "كنت صادق، هو خسر روح"))
	else:
		_say("الخصم صدقك. كمل دورك")
		enemy_peek[peeked] = says_live
	if not _game_over():
		state = PLAY
		_refresh()

func use_item(id: String) -> void:
	if state != PLAY:
		return
	if id == "lens" and not used_lens:
		_say("المس السلك اللي تبي تشوفه")
		state = CLAIM
		peeked = -1
	elif id == "tape" and r.items[0].tape:
		_say("المس السلك اللي تبي تقفله على الخصم")
		state = TAPE
	elif id == "double" and r.use_double():
		_say("الانفجار الجاي ينقص روحين")
		_refresh()
	elif id == "shuffle" and r.use_shuffle():
		known.clear()
		my_peek.clear()
		enemy_peek.clear()
		_say("الأسلاك تخلطت")
		_refresh()

func tap_wire(i: int) -> void:
	if r.cut[i]:
		return
	if state == TAPE:
		if r.use_tape(i):
			_say("قفلت السلك، دور الخصم")
			_refresh()
			state = IDLE
			if await _pause():
				_enemy_turn()
		else:
			state = PLAY
	elif state == CLAIM and peeked < 0:
		peeked = i
		used_lens = true
		my_peek[i] = r.wires[i]
		_refresh()
		_say("السلك " + ("مفخخ" if r.wires[i] else "سليم") + "\nشن تقول للخصم؟")
		_lamps("قوله: سليم", "قوله: مفخخ")

func _near(point: Vector3, at: Vector2, radius: float) -> bool:
	return cam.unproject_position(point).distance_to(at) < radius

func _wire_at(at: Vector2) -> int:
	for i in 6:
		var a := cam.unproject_position(Vector3(-1.75 + i * 0.7, 0.55, -1.1))
		var b := cam.unproject_position(Vector3(-1.75 + i * 0.7, 0.55, 1.1))
		if Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at) < 40.0:
			return i
	return -1

func _unhandled_input(event: InputEvent) -> void:
	# اللمس يوصل كأحداث ماوس تلقائياً
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var at: Vector2 = event.position
	if event.pressed:
		press = at
		return
	var move := at - press
	if move.length() > 60.0:
		if state != PLAY:
			return
		if absf(move.x) > absf(move.y):
			# سحبة بالعرض: أول سلك تقطعه
			for step in 21:
				var i := _wire_at(press.lerp(at, step / 20.0))
				if i >= 0 and r.can_cut(i):
					do_cut(i, 0)
					return
		elif move.y < 0:
			var i := _wire_at(press)
			if i >= 0 and r.can_cut(i):
				do_cut(i, 1)
		return
	if yes_lamp.visible and _near(yes_lamp.position, at, 90):
		if state == OVER:
			restart()
		elif state == ANSWER:
			_answer(true)
		elif state == CLAIM:
			_claim(false)
		return
	if no_lamp.visible and _near(no_lamp.position, at, 90):
		if state == ANSWER:
			_answer(false)
		elif state == CLAIM:
			_claim(true)
		return
	for id in items:
		if items[id].visible and _near(items[id].position, at, 60):
			use_item(id)
			return
	var i := _wire_at(at)
	if i >= 0:
		tap_wire(i)

func _process(delta: float) -> void:
	time += delta
	timer_label.text = "00:%02d" % (59 - int(time) % 60)
	shake = maxf(shake - delta, 0.0)
	cam.h_offset = randf_range(-shake, shake) * 0.4
	cam.v_offset = randf_range(-shake, shake) * 0.4
