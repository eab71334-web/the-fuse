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
var message: Label
var sounds := {}
var press := Vector2.ZERO
var shake := 0.0
var time := 0.0
var rig: Node3D          # الصحن الدوار وعليه القنبلة والأسلاك
var rig_far := false
var lamp: OmniLight3D
var candle: OmniLight3D
var my_hand: Node3D
var foe_hands: Array[Node3D] = []
var foe_head: Node3D
var bulbs := [[], []]
var fade: ColorRect
var credit: Label
var intro_cam := false

const CAM_POS = Vector3(0, 4.3, 5.3)
const CAM_LOOK = Vector3(0, 0.7, -1.3)
const NEAR_Z = 0.7
const FAR_Z = -1.7

func _ready() -> void:
	_build_room()
	_build_bomb()
	_build_items()
	_build_ui()
	_build_hands()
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
	if wait > 0.5:
		_intro()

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
	var bump := NoiseTexture2D.new()
	bump.noise = noise
	bump.seamless = true
	bump.as_normal_map = true
	bump.bump_strength = 6.0
	m.normal_enabled = true
	m.normal_texture = bump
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
	env.background_color = Color("030405")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("35505C")
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("0A1114")
	env.fog_density = 0.035
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	cam = Camera3D.new()
	cam.fov = 55
	add_child(cam)
	cam.look_at_from_position(CAM_POS, CAM_LOOK)

	lamp = OmniLight3D.new()
	lamp.position = Vector3(0, 3.6, -0.6)
	lamp.light_color = Color("FFC27A")
	lamp.light_energy = 4.6
	lamp.omni_range = 12
	lamp.shadow_enabled = true
	add_child(lamp)
	var rim := OmniLight3D.new()
	rim.position = Vector3(2.2, 3.0, -3.4)
	rim.light_color = Color("6FA8C8")
	rim.light_energy = 2.2
	rim.omni_range = 5
	add_child(rim)

	var table := _grain(_mat(Color("3B281C"), 0.45, 0.55))
	_box(Vector3(9, 0.35, 8.4), Vector3(0, -0.18, -0.6), table)
	var iron := _grain(_mat(Color("2A2622"), 0.85, 0.45))
	for x in [-4.55, 4.55]:
		_box(Vector3(0.25, 0.5, 8.5), Vector3(x, -0.1, -0.6), iron)
		for k in 9:
			_cyl(0.06, 0.06, Vector3(x, 0.18, -4.4 + k * 0.95), _mat(Color("8A6A45"), 0.9, 0.35))
	_box(Vector3(9.3, 0.5, 0.25), Vector3(0, -0.1, -4.85), iron)

	var concrete := _grain(_mat(Color("3A4240"), 0.0, 0.95))
	_box(Vector3(20, 12, 0.4), Vector3(0, 2, -8), concrete)
	for x in [-9.0, 9.0]:
		_box(Vector3(0.4, 12, 18), Vector3(x, 2, 0), concrete)
	_box(Vector3(20, 0.3, 20), Vector3(0, -3.5, 0), concrete)
	# أنابيب صدئة
	var rust := _grain(_mat(Color("6B3A1F"), 0.8, 0.55))
	for y in [3.4, 3.9]:
		_cyl(0.16, 18, Vector3(0, y, -7.5), rust).rotation.z = PI / 2
	for x in [-6.0, -5.4, 5.8]:
		_cyl(0.2, 12, Vector3(x, 1, -7.5), rust)
		for y in [0.0, 2.2]:
			_cyl(0.3, 0.14, Vector3(x, y, -7.5), iron)
	# سلاسل متدلية
	var link := TorusMesh.new()
	link.inner_radius = 0.09
	link.outer_radius = 0.15
	for x in [-3.9, 3.6, 4.6]:
		for k in 16:
			var l := _mesh(link, Vector3(x, 5.0 - k * 0.2, -5.6), iron)
			l.rotation = Vector3(PI / 2, (k % 2) * PI / 2, 0)
	# خطوط عدّ على الحيط
	var chalk := _mat(Color("8F9690"), 0.0, 1.0)
	for g in 4:
		for k in 4:
			_box(Vector3(0.04, 0.5, 0.02), Vector3(2.4 + g * 0.8 + k * 0.12, 1.9, -7.78), chalk)
		_box(Vector3(0.6, 0.04, 0.02), Vector3(2.58 + g * 0.8, 1.9, -7.76), chalk).rotation.z = 0.5
	# لمبة معلقة بغطاء
	_cyl(0.02, 3.0, Vector3(0, 5.6, -0.6), iron)
	var shade := CylinderMesh.new()
	shade.top_radius = 0.12
	shade.bottom_radius = 0.6
	shade.height = 0.4
	_mesh(shade, Vector3(0, 4.0, -0.6), iron).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# شموع وعلب قديمة
	var wax := _mat(Color("C9B98F"), 0.0, 0.7)
	for c in [Vector3(-3.8, 0.35, -3.6), Vector3(-3.45, 0.22, -3.35)]:
		_cyl(0.14, c.y * 2.0, c, wax)
		var flame := SphereMesh.new()
		flame.radius = 0.05
		flame.height = 0.18
		_mesh(flame, Vector3(c.x, c.y * 2.0 + 0.1, c.z), _mat(Color("FF9A30"), 0.0, 0.5, 4.0))
	candle = OmniLight3D.new()
	candle.position = Vector3(-3.6, 1.1, -3.4)
	candle.light_color = Color("FF8A30")
	candle.omni_range = 3.5
	add_child(candle)
	for c in [Vector3(3.7, 0.3, -3.5), Vector3(3.3, 0.3, -3.9)]:
		_cyl(0.22, 0.6, c, rust)

	# الخصم: راس ويدين فقط
	foe_head = _model("mask", Vector3(0, 2.3, -4.4), 2.4, Vector3.ZERO)
	for side in [-1.0, 1.0]:
		var hand := _glove(side, Vector3(side * 2.4, 0.4, -2.8), 1.5, Vector3(0, -90, 0))
		_tint(hand, Color(0.55, 0.5, 0.45))
		foe_hands.append(hand)

func _build_hands() -> void:
	my_hand = Node3D.new()
	my_hand.position = Vector3(2.0, 0.5, 5.5)
	add_child(my_hand)
	_model("cutter", Vector3(0, 0, -0.6), 1.5, Vector3(0, -90, 0), my_hand)
	var glove := _glove(1.0, Vector3(0.25, 0.05, 0.35), 1.4, Vector3(0, 90, 0), my_hand)
	_tint(glove, Color(0.5, 0.45, 0.4))
	my_hand.visible = false

# يد تمشي للسلك وترجع
func _reach(hand: Node3D, target: Vector3) -> void:
	var home := hand.position
	hand.visible = true
	var t := create_tween()
	var d := clampf(wait * 0.2, 0.001, 0.35)
	t.tween_property(hand, "position", target, d).set_trans(Tween.TRANS_QUAD)
	t.tween_interval(d)
	t.tween_property(hand, "position", home, d)
	if hand == my_hand:
		t.tween_callback(hand.hide)

func _wire_point(i: int, z: float) -> Vector3:
	return rig.to_global(Vector3(-1.5 + i * 0.6, 0.5, z))

# الصحن يدور ويوصل القنبلة قدام صاحب الدور
func _turn_table(far: bool) -> bool:
	var id := game_id
	if far != rig_far:
		rig_far = far
		var d := clampf(wait * 0.7, 0.001, 1.1)
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC)
		t.tween_property(rig, "position:z", FAR_Z if far else NEAR_Z, d)
		t.tween_property(rig, "rotation:y", PI if far else 0.0, d)
		await t.finished
	return id == game_id

func _intro() -> void:
	var id := game_id
	state = IDLE
	intro_cam = true
	fade.color = Color.BLACK
	credit.visible = true
	lamp.light_energy = 0.0
	foe_head.position.y = -1.0
	rig.position.y = 4.0
	cam.look_at_from_position(Vector3(0, 6.5, 8.0), Vector3(0, 1.5, -3))
	_say("")
	var t := create_tween()
	t.tween_interval(1.6)
	t.tween_property(fade, "color:a", 0.0, 0.8)
	t.tween_callback(credit.hide)
	for e in [2.0, 0.0, 3.0, 0.4, 4.6]:
		t.tween_property(lamp, "light_energy", e, 0.12)
	t.tween_method(func(k: float): cam.look_at_from_position(Vector3(0, 6.5, 8.0).lerp(CAM_POS, k), Vector3(0, 1.5, -3).lerp(CAM_LOOK, k)), 0.0, 1.0, 1.6).set_trans(Tween.TRANS_SINE)
	t.tween_property(foe_head, "position:y", 2.3, 1.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(rig, "position:y", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func(): shake = 0.2)
	await t.finished
	intro_cam = false
	if id == game_id:
		state = PLAY
		_say("اسحب بالعرض على سلك باش تقصه، أو لفوق باش تجبر خصمك")

# ملف القفاز فيه الفردتين في شبكة وحدة، نقسمه ونأخذ وحدة
func _glove(side: float, pos: Vector3, size: float, rot: Vector3, parent: Node = self) -> Node3D:
	var scene: Node3D = load("res://models/glove.glb").instantiate()
	var src: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var arrays := src.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := src.mesh.get_aabb()
	var axis := box.get_longest_axis_index()
	var mid := box.get_center()[axis]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, index.size(), 3):
		var c := (verts[index[t]][axis] + verts[index[t + 1]][axis] + verts[index[t + 2]][axis]) / 3.0
		if (c - mid) * side < 0.0:
			continue
		for k in 3:
			var v := index[t + k]
			st.set_normal(arrays[Mesh.ARRAY_NORMAL][v])
			st.set_uv(arrays[Mesh.ARRAY_TEX_UV][v])
			st.add_vertex(verts[v])
	st.generate_tangents()
	var half := st.commit()
	half.surface_set_material(0, src.mesh.surface_get_material(0))
	scene.free()
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	var turned := Node3D.new()
	turned.rotation_degrees = rot
	holder.add_child(turned)
	var node := MeshInstance3D.new()
	node.mesh = half
	turned.add_child(node)
	# نفس اتجاه المجسم الأصلي (Z لفوق) ونوسطه
	var b := half.get_aabb()
	var scale_to := size / b.get_longest_axis_size()
	var basis := Basis(Vector3.RIGHT, -PI / 2).scaled(Vector3.ONE * scale_to)
	node.transform = Transform3D(basis, -(basis * b.get_center()))
	print("glove half %s axis %d" % [b.size, axis])
	return holder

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
	var iron := _grain(_mat(Color("2A2622"), 0.85, 0.45))
	_cyl(2.0, 0.12, Vector3(0, 0.03, -0.5), iron)
	rig = Node3D.new()
	rig.position = Vector3(0, 0, NEAR_Z)
	add_child(rig)
	_cyl(1.9, 0.14, Vector3(0, 0.1, 0), _grain(_mat(Color("4A3426"), 0.7, 0.5)), rig)
	var steel := _grain(_mat(Color("3E4438"), 0.8, 0.45))
	_box(Vector3(3.6, 0.35, 0.35), Vector3(0, 0.32, -0.75), steel, rig)
	_box(Vector3(3.6, 0.35, 0.35), Vector3(0, 0.32, 0.95), steel, rig)
	_model("bomb", Vector3(0, 0.8, -1.2), 3.2, Vector3.ZERO, rig)
	timer_label = _text3d("00:59", Vector3(0, 1.25, -0.8), 44, DANGER, rig)
	for i in 6:
		var x := -1.5 + i * 0.6
		var mat := _mat(Color(WIRE_COLORS[i]).darkened(0.25), 0.1, 0.3)
		var halves := []
		for side in [-1, 1]:
			var pivot := Node3D.new()
			pivot.position = Vector3(x, 0.55, -0.75 if side < 0 else 0.95)
			rig.add_child(pivot)
			_cyl(0.065, 0.88, Vector3(0, 0, -side * 0.42), mat, pivot).rotation.x = PI / 2
			_cyl(0.11, 0.16, Vector3.ZERO, _mat(Color("8A6A45"), 0.95, 0.3), pivot)
			halves.append(pivot)
		wire_nodes.append(halves)
		marks.append(_text3d("", Vector3(x, 0.85, 0.5), 56, BONE, rig))

func _item(id: String, pos: Vector3) -> void:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	var metal := _grain(_mat(Color("8C8C88"), 0.9, 0.3))
	match id:
		"lens":
			_model("lens", Vector3.ZERO, 1.2, Vector3.ZERO, n)
		"tape":
			var roll := TorusMesh.new()
			roll.inner_radius = 0.16
			roll.outer_radius = 0.38
			_mesh(roll, Vector3.ZERO, _grain(_mat(Color("23272A"), 0.2, 0.35)), n)
		"double":
			_model("cutter", Vector3.ZERO, 1.2, Vector3.ZERO, n)
		"shuffle":
			# مقبض دوار
			_cyl(0.34, 0.12, Vector3.ZERO, metal, n)
			for k in 3:
				_box(Vector3(0.08, 0.1, 0.8), Vector3(0, 0.1, 0), metal, n).rotation.y = k * PI / 3
			_cyl(0.12, 0.2, Vector3(0, 0.14, 0), _mat(DANGER.darkened(0.4), 0.6, 0.3), n)
	_text3d(ITEM_NAMES[id], Vector3(0, 0.15, 0.55), 36, BONE.darkened(0.2), n)
	items[id] = n

func _lamp_button(color: Color, pos: Vector3, text: String) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	_cyl(0.42, 0.18, Vector3.ZERO, _grain(_mat(Color("333333"), 0.9, 0.4)), n)
	var dome := SphereMesh.new()
	dome.radius = 0.3
	dome.height = 0.42
	_mesh(dome, Vector3(0, 0.13, 0), _mat(color, 0.1, 0.15, 1.4), n)
	_text3d(text, Vector3(0, 0.75, 0), 46, BONE, n).name = "Text"
	n.visible = false
	return n

func _build_items() -> void:
	var spots := {"lens": Vector3(-3.6, 0.2, -0.4), "tape": Vector3(-3.2, 0.15, 1.8), "double": Vector3(3.6, 0.15, -0.4), "shuffle": Vector3(3.2, 0.15, 1.8)}
	for id in ITEM_NAMES:
		_item(id, spots[id])
	yes_lamp = _lamp_button(Color("6BBF59"), Vector3(-2.7, 0.15, 1.0), "")
	no_lamp = _lamp_button(DANGER, Vector3(2.7, 0.15, 1.0), "")
	# الأرواح: لمبات حمراء على الطاولة
	var dome := SphereMesh.new()
	dome.radius = 0.13
	dome.height = 0.24
	for p in 2:
		for k in 3:
			var at := Vector3(-3.7 + k * 0.4, 0.15, 2.8) if p == 0 else Vector3(-0.4 + k * 0.4, 0.15, -4.3 + 0.7)
			if p == 1:
				at = Vector3(2.7 + k * 0.4, 0.15, -2.0)
			_cyl(0.16, 0.12, at, _mat(Color("222222"), 0.9, 0.4))
			bulbs[p].append(_mesh(dome, at + Vector3(0, 0.1, 0), _mat(DANGER, 0.1, 0.2, 2.0)))

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	# إطار معتم حول الشاشة
	var vignette := ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;\nvoid fragment() { vec2 d = UV - vec2(0.5); COLOR = vec4(0.0, 0.0, 0.0, smoothstep(0.2, 0.55, dot(d, d) * 1.4) * 0.92); }"
	var sm := ShaderMaterial.new()
	sm.shader = shader
	vignette.material = sm
	layer.add_child(vignette)
	message = Label.new()
	message.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	message.offset_top = -80
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message.add_theme_font_size_override("font_size", 28)
	message.add_theme_color_override("font_color", BONE)
	message.add_theme_color_override("font_outline_color", Color.BLACK)
	message.add_theme_constant_override("outline_size", 8)
	layer.add_child(message)
	fade = ColorRect.new()
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.color = Color(0, 0, 0, 0)
	layer.add_child(fade)
	# رخصة CC BY تطلب ذكر أصحاب المجسمات داخل اللعبة
	credit = Label.new()
	credit.text = "THE FUSE\n\n3D (CC BY 4.0, modified): Time Bomb - barism09 | Garden Scissors - Luna_Vanhaezebrouck\nMagnifying Glass - re1monsen | Gas Mask - csheffield | Military gloves - Karnaval\nsketchfab.com - creativecommons.org/licenses/by/4.0"
	credit.set_anchors_preset(Control.PRESET_FULL_RECT)
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	credit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credit.add_theme_font_size_override("font_size", 18)
	credit.visible = false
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
	for p in 2:
		for k in 3:
			bulbs[p][k].visible = k < r.lives[p]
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
	state = IDLE
	_lamps("", "")
	if not await _turn_table(false):
		return
	if not intro_cam:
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
	var target := _wire_point(i, 0.1)
	if cutter == 0:
		_reach(my_hand, target + Vector3(0.2, 0.2, 0.6))
	else:
		var hand := foe_hands[0 if target.x < 0 else 1]
		_reach(hand, target + Vector3(0, 0.25, -0.5))
	var boom := r.cut_wire(i, cutter)
	_say(who + (" قص... انفجار! 💥" if boom else " قص... سليم"))
	if boom:
		_play("boom")
		shake = 0.6
		fade.color = Color(1.0, 0.55, 0.2, 0.9)
		create_tween().tween_property(fade, "color:a", 0.0, 0.7)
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
	if not await _turn_table(true):
		return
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
		var a := cam.unproject_position(_wire_point(i, -0.7))
		var b := cam.unproject_position(_wire_point(i, 0.9))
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
	timer_label.text = "00:%02d  [%d]" % [59 - int(time) % 60, r.live_left()]
	shake = maxf(shake - delta, 0.0)
	# تنفس اللاعب ورمشة اللمبة والشمعة
	cam.h_offset = randf_range(-shake, shake) * 0.4 + sin(time * 0.7) * 0.015
	cam.v_offset = randf_range(-shake, shake) * 0.4 + sin(time * 1.4) * 0.012
	candle.light_energy = 1.2 + sin(time * 13.0) * 0.15 + randf() * 0.2
	if not intro_cam:
		lamp.light_energy = 1.0 if randf() < 0.006 else 4.6
		foe_head.rotation.y = sin(time * 0.4) * 0.12
