extends RefCounted
# قواعد اللعبة بدون واجهة. 0 = اللاعب، 1 = الخصم

var lives := [3, 3]
var wires: Array[bool] = []  # true = مفخخ
var cut: Array[bool] = []
var turn := 0
var round_no := 0
var taped := -1          # سلك مقفول على صاحب الدور
var double_cut := false  # الانفجار الجاي ينقص روحين
var items := [{}, {}]

func new_round() -> void:
	round_no += 1
	wires.assign([true, true, false, false, false, false])
	wires.shuffle()
	cut.assign([false, false, false, false, false, false])
	taped = -1
	double_cut = false
	for p in 2:
		items[p] = {"tape": true, "double": true, "shuffle": true}

func winner() -> int:
	if lives[0] <= 0:
		return 1
	if lives[1] <= 0:
		return 0
	return -1

func uncut() -> Array[int]:
	var out: Array[int] = []
	for i in cut.size():
		if not cut[i]:
			out.append(i)
	return out

func live_left() -> int:
	var n := 0
	for i in uncut():
		if wires[i]:
			n += 1
	return n

func can_cut(i: int) -> bool:
	return not cut[i] and i != taped

# cutter هو اللي يقص. ترجع true لو انفجر
func cut_wire(i: int, cutter: int) -> bool:
	assert(can_cut(i))
	cut[i] = true
	var boom: bool = wires[i]
	var forced := cutter != turn
	if boom:
		lives[cutter] -= 2 if double_cut else 1
		turn = 1 - cutter
	elif forced:
		turn = cutter
	taped = -1
	double_cut = false
	if live_left() == 0:
		new_round()
	return boom

func use_tape(i: int) -> bool:
	# القفل يتفعل على الخصم: ينتقل له الدور
	if not items[turn].tape or cut[i] or uncut().size() < 2:
		return false
	items[turn].tape = false
	taped = i
	turn = 1 - turn
	return true

func use_double() -> bool:
	if not items[turn].double:
		return false
	items[turn].double = false
	double_cut = true
	return true

func use_shuffle() -> bool:
	if not items[turn].shuffle:
		return false
	items[turn].shuffle = false
	var left := uncut()
	var values := []
	for i in left:
		values.append(wires[i])
	values.shuffle()
	for k in left.size():
		wires[left[k]] = values[k]
	return true

# ترجع رقم اللي خسر روح بعد التكذيب
func challenge(i: int, claim_live: bool, claimer: int) -> int:
	var loser := claimer if wires[i] != claim_live else 1 - claimer
	lives[loser] -= 1
	return loser
