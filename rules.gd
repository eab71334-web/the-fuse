extends RefCounted
# قواعد اللعبة بدون واجهة. 0 = اللاعب، 1 = الخصم

var lives := [3, 3]
var wires: Array[bool] = []  # true = مفخخ
var cut: Array[bool] = []
var turn := 0

func new_round() -> void:
	wires.assign([true, true, false, false, false, false])
	wires.shuffle()
	cut.assign([false, false, false, false, false, false])

func winner() -> int:
	if lives[0] <= 0:
		return 1
	if lives[1] <= 0:
		return 0
	return -1

func live_left() -> int:
	var n := 0
	for i in wires.size():
		if wires[i] and not cut[i]:
			n += 1
	return n

# cutter هو اللي يقص. ترجع true لو انفجر
func cut_wire(i: int, cutter: int) -> bool:
	assert(not cut[i])
	cut[i] = true
	var boom: bool = wires[i]
	var forced := cutter != turn
	if boom:
		lives[cutter] -= 1
		turn = 1 - cutter
	elif forced:
		turn = cutter
	if live_left() == 0:
		new_round()
	return boom

# ترجع رقم اللي خسر روح بعد التكذيب
func challenge(i: int, claim_live: bool, claimer: int) -> int:
	var loser := claimer if wires[i] != claim_live else 1 - claimer
	lives[loser] -= 1
	return loser
