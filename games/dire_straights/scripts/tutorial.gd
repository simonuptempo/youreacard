extends GameTutorial
## How to Play Dire Straights, step by step with animations.

const CARD := Vector2(110, 154)
const RED := Color("#e5483d")
const GOLD := Color("#ffb627")


func _init() -> void:
	game_name = "Dire Straights"
	accent = Color("#d9b47c")
	bg_color = Color("#211e2d")
	panel_color = Color("#383347")
	menu_scene = "res://games/dire_straights/scenes/main.tscn"
	play_scene = "res://games/dire_straights/scenes/game.tscn"
	steps = [
		["DODGE STRAIGHTS", "3 or more values in a row cost you points. Lowest score wins."],
		["EVERY TURN: TAKE · PASS · DISCARD", "Three quick steps, then it's the next player's turn."],
		["LONGER STRAIGHTS HURT MORE", "Suits don't matter. Ace counts low or high."],
		["One Set to the Rescue", "Your best 3- or 4-of-a-kind cancels a straight of the same length."],
		["THE FINAL PASS", "After 7 rounds, everyone passes one card left at the same time."],
		["MAKE THE CARDS YOURS", "Every card has a character. Put yourself on them!"],
	]


func _build_step(i: int) -> void:
	match i:
		0: _intro()
		1: _turn()
		2: _scoring()
		3: _sets()
		4: _final()
		5: personalize(DSCardView, c(7, "H"), "trickster", "dire_straights", "Tap a card to put yourself, your friends or your pets on it. Your cards are shared with the other games.", "res://games/dire_straights/scenes/tutorial.tscn")


## A row of cards with a red band under the straight.
func _intro() -> void:
	var hand := [c(2, "C"), c(7, "H"), c(8, "S"), c(9, "D"), c(12, "C")]
	for k in hand.size():
		pop(card(DSCardView, hand[k], Vector2(20 + k * 138, 80), Vector2(126, 176)), k * 0.12)
	var band := bar("7-8-9: +3 points", Vector2(158, 280), Vector2(402, 44), RED)
	pop(band, 0.9)
	pop(label("Everyone starts with 20 cards and tries to break up their straights. When the game ends, every straight in your hand scores points against you.", Vector2(60, 400), Vector2(600, 130), 24), 1.3)
	pop(bold("Lowest score wins!", Vector2(40, 650), Vector2(640, 44), 32), 1.8)


## Take a card, pass one left, discard one.
func _turn() -> void:
	card(DSCardView, c(2, "S"), Vector2(150, 0), CARD, true)
	card(DSCardView, c(5, "D"), Vector2(460, 0), CARD)
	label("Face-down pile", Vector2(110, 158), Vector2(190, 28), 18, UI.MUTED)
	label("Discard pile", Vector2(420, 158), Vector2(190, 28), 18, UI.MUTED)
	var hand_y := 440.0
	var hand: Array = []
	for k in 4:
		hand.append(card(DSCardView, c([3, 6, 10, 13][k], "SHCS"[k]), Vector2(40 + k * 140, hand_y), CARD))
	label("Your hand", Vector2(40, hand_y + 160), Vector2(640, 28), 18, UI.MUTED)
	var y := 210.0
	# 1. Take: a face-down card flips into your hand.
	pop(bar("1. Take a card from either pile", Vector2(80, y), Vector2(560, 50), Color("#2f3866")), 0.3)
	var taken := card(DSCardView, c(2, "S"), Vector2(150, 0), CARD, true)
	move(taken, Vector2(600, hand_y), 0.6)
	flip(taken, c(11, "H"), 0.9)
	# 2. Pass: one card goes up and away to the player on your left.
	pop(bar("2. Pass one to the player on your left", Vector2(80, y + 60), Vector2(560, 50), Color("#2f3866")), 1.8)
	move(hand[1], Vector2(26, 0), 2.1, 0.7)
	label("Player on left",Vector2(6,158),Vector2(140,28),16,UI.MUTED)
	# 3. Discard: one card lands face up on the discard pile.
	pop(bar("3. Discard one, face up", Vector2(80, y + 120), Vector2(560, 50), Color("#2f3866")), 3.0)
	move(hand[2], Vector2(460, 0), 3.3, 0.7)
	pop(label("The game shows each step with a blinking frame, so you always know what to tap.", Vector2(60, 650), Vector2(600, 80), 22, UI.MUTED), 4.0)


func _scoring() -> void:
	var rows := [[3, "3"], [4, "6"], [5, "10"], [6, "15"]]
	for k in rows.size():
		var n: int = rows[k][0]
		var y := 10 + k * 120
		for j in n:
			pop(card(DSCardView, c(4 + j, "SHDC"[j % 4]), Vector2(20 + j * 70, y), Vector2(64, 90)), k * 0.35 + j * 0.05)
		pop(bar("%d in a row: +%s" % [n, rows[k][1]], Vector2(450, y + 22), Vector2(250, 46), RED), k * 0.35 + 0.3)
	pop(label("An Ace counts low (A-2-3) or high (Q-K-A), but never K-A-2.", Vector2(60, 500), Vector2(600, 70), 23), 1.6)


func _sets() -> void:
	for j in 3:
		pop(card(DSCardView, c(5 + j, "SHD"[j]), Vector2(30 + j * 100, 20), Vector2(96, 134)), j * 0.1)
	var band := bar("+3", Vector2(30, 165), Vector2(296, 40), RED)
	pop(band, 0.4)
	for j in 3:
		pop(card(DSCardView, c(12, "SHC"[j]), Vector2(400 + j * 100, 20), Vector2(96, 134)), 0.8 + j * 0.12)
	label("Three Queens", Vector2(400, 165), Vector2(296, 40), 22, GOLD)
	var tw := tween()
	tw.tween_interval(1.8)
	tw.tween_callback(func():
		band.add_theme_stylebox_override("panel", UI.box(GOLD, 10))
		(band.get_child(0) as Label).text = "+0"
		(band.get_child(0) as Label).add_theme_color_override("font_color", Color("#1b2038")))
	pop(bold("Three Queens wipe out the 5-6-7!", Vector2(40, 240), Vector2(640, 44), 28, GOLD), 2.0)
	pop(label("Your best set cancels one straight: three of a kind cancels a 3-card straight, four of a kind a 4-card straight.", Vector2(60, 310), Vector2(600, 110), 23), 2.4)


func _final() -> void:
	route(PackedVector2Array([Vector2(420,85),Vector2(540,85),Vector2(600,180)]))
	route(PackedVector2Array([Vector2(610,355),Vector2(610,465),Vector2(430,465)]))
	route(PackedVector2Array([Vector2(295,465),Vector2(100,465),Vector2(100,355)]))
	route(PackedVector2Array([Vector2(100,185),Vector2(100,85),Vector2(295,85)]))
	var seats := [Vector2(310, 0), Vector2(560, 200), Vector2(310, 400), Vector2(50, 200)]
	var names := [Profile.face_name("illusionist"), Profile.face_name("locksmith"), "You", Profile.face_name("pickpocket")]
	var views: Array = []
	for k in 4:
		label(names[k], seats[k] + Vector2(-30, 150), Vector2(180, 28), 20, UI.MUTED)
		var v := card(DSCardView, c(2, "S"), seats[k], Vector2(100, 140), true)
		pop(v, k * 0.1)
		views.append(v)
	for k in 4:
		move(views[k], seats[(k + 1) % 4], 1.0, 0.8)
	pop(bold("Everyone passes left at once!", Vector2(40, 600), Vector2(640, 40), 26), 1.9)
	pop(label("Then hands are revealed and scored. Tied? Sudden death: one more round, and only the tied players can win.", Vector2(60, 650), Vector2(600, 100), 22), 2.3)
