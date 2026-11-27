extends GameTutorial
## How to Play Yass Queen, step by step with animations.

const CARD := Vector2(110, 154)
const GOLD := Color("#ffc83d")
const PINK := Color("#ff7aa8")
const RED := Color("#e5483d")


func _init() -> void:
	game_name = "Yass Queen"
	bg_color = Color("#221830")
	panel_color = Color("#2b2546")
	menu_scene = "res://games/yass_queen/scenes/main.tscn"
	play_scene = "res://games/yass_queen/scenes/game.tscn"
	steps = [
		["LURE THE RIGHT QUEEN", "Win over her supporters: the cards of her suit."],
		["COUNT YOUR POINTS", "Add up one suit. Each card of the other color costs 1."],
		["EVERY TURN: DRAW · GIVE · DISCARD", "Draw two, give any card to an opponent, discard down to 10."],
		["60 POINTS: CALL A QUEEN", "Draw from the Queen pile. The right queen wins!"],
		["THE WRONG QUEEN?", "Keep her and build her suit, or release her to the Court."],
		["LURE HER AWAY", "60 in her suit, and more points than her holder: she's yours."],
		["YOU ARE THE QUEEN OF HEARTS", "Put yourself, your friends and your pets on the cards."],
	]


func _build_step(i: int) -> void:
	match i:
		0: _intro()
		1: _points()
		2: _turn()
		3: _call()
		4: _wrong()
		5: _lure()
		6: personalize(YQCardView, c(12, "H"), "you", "yass_queen", "Tap the Queen of Hearts to put yourself on her. Your cards are shared with the other games.", "res://games/yass_queen/scenes/tutorial.tscn")


func _meter(suit: String, pos: Vector2, w: float, start: int) -> Array:
	var m := UI.panel(pos, Vector2(w, 70), Color("#2b2546"), 14)
	stage.add_child(m)
	var icon_col := RED if suit in ["H", "D"] else Color("#eae6f2")
	var sym := _Suit.new()
	sym.suit = suit
	sym.color = icon_col
	sym.position = Vector2(12, 12)
	sym.size = Vector2(30, 30)
	m.add_child(sym)
	var n := UI.label(str(start), Vector2(48, 4), Vector2(120, 44), 32, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	n.add_theme_font_override("font", UI.font(900))
	m.add_child(n)
	m.add_child(UI.label("/60", Vector2(w - 70, 10), Vector2(56, 30), 18, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	var track := UI.panel(Vector2(12, 50), Vector2(w - 24, 12), Color(1, 1, 1, 0.08), 6)
	m.add_child(track)
	var fill := UI.panel(Vector2(12, 50), Vector2(maxf(12, (w - 24) * start / 60.0), 12), Color("#9b7fd6"), 6)
	m.add_child(fill)
	return [m, n, fill, w - 24]


## Count a meter up (or down) to `to` after `delay`.
func _count_to(mt: Array, from: int, to: int, delay: float, dur := 0.8) -> void:
	var n: Label = mt[1]
	var fill: Panel = mt[2]
	var full: float = mt[3]
	var tw := tween()
	tw.tween_interval(delay)
	tw.tween_method(func(v: float):
		n.text = str(int(round(v)))
		fill.size.x = maxf(12, full * clampf(v / 60.0, 0, 1))
		if v >= 60:
			n.add_theme_color_override("font_color", GOLD)
			fill.add_theme_stylebox_override("panel", UI.box(GOLD, 6)), float(from), float(to), dur)


func _intro() -> void:
	var suits := ["S", "D", "C", "H"]
	for k in 4:
		var v := card(YQCardView, c(12, suits[k]), Vector2(36 + k * 166, 30), Vector2(150, 210), true)
		pop(v, k * 0.12)
		flip(v, c(12, suits[k]), 0.9 + k * 0.2)
	pop(label("The four Queens wait face down in their own pile. Pick the one you want to rule your land, and collect her suit.", Vector2(60, 290), Vector2(600, 110), 24), 1.8)
	pop(label("Everyone starts with 10 cards.", Vector2(60, 420), Vector2(600, 40), 24, UI.MUTED), 2.2)


func _points() -> void:
	var cards := [c(13, "H"), c(9, "H"), c(5, "H"), c(10, "D"), c(7, "S")]
	var notes := ["+13", "+9", "+5", "+0", "−1"]
	var colors := [Color("#8fe3a0"), Color("#8fe3a0"), Color("#8fe3a0"), UI.MUTED, RED]
	var mt := _meter("H", Vector2(160, 300), 400, 0)
	pop(mt[0])
	var total := 0
	var vals := [13, 9, 5, 0, -1]
	for k in 5:
		pop(card(YQCardView, cards[k], Vector2(20 + k * 138, 20), Vector2(126, 176)), 0.2 + k * 0.35)
		pop(bold(notes[k], Vector2(20 + k * 138, 204), Vector2(126, 40), 28, colors[k]), 0.4 + k * 0.35)
		_count_to(mt, total, total + vals[k], 0.45 + k * 0.35, 0.3)
		total += vals[k]
	pop(label("Hearts: 13 + 9 + 5 = 27. The 10 of Diamonds is the same color: 0. The 7 of Spades is the other color: −1. Total 26.", Vector2(50, 400), Vector2(620, 110), 22), 2.2)
	pop(label("J = 11 · K = 13 · A = 14. A meter for each suit does the math for you.", Vector2(50, 530), Vector2(620, 70), 22, UI.MUTED), 2.6)


func _turn() -> void:
	card(YQCardView, c(2, "S"), Vector2(80, 0), CARD, true)
	label("Draw pile", Vector2(40, 158), Vector2(190, 28), 18, UI.MUTED)
	var slot := UI.panel(Vector2(270, 0), CARD, Color(1, 1, 1, 0.05), 12)
	stage.add_child(slot)
	label("Discards", Vector2(230, 158), Vector2(190, 28), 18, UI.MUTED)
	label(_rival() + "'s hand", Vector2(460, 0), Vector2(220, 28), 18, UI.MUTED)
	stage.add_child(UI.panel(Vector2(490, 34), Vector2(160, 110), panel_color, 14))
	var hand_y := 470.0
	var hand: Array = []
	for k in 4:
		hand.append(card(YQCardView, c([4, 8, 11, 6][k], "SHHC"[k]), Vector2(24 + k * 114, hand_y), CARD))
	label("Your hand", Vector2(40, hand_y + 160), Vector2(640, 28), 18, UI.MUTED)
	var y := 230.0
	pop(bar("1. Draw two cards", Vector2(80, y), Vector2(560, 50), Color("#2f3866")), 0.3)
	for k in 2:
		var d := card(YQCardView, c(2, "S"), Vector2(80, 0), CARD, true)
		move(d, Vector2(24 + (4 + k) * 114, hand_y), 0.6 + k * 0.25)
		flip(d, [c(13, "H"), c(3, "S")][k], 1.0 + k * 0.25)
		hand.append(d)
	pop(bar("2. Give any card to an opponent", Vector2(80, y + 60), Vector2(560, 50), Color("#2f3866")), 1.9)
	move(hand[0], Vector2(515, 34), 2.2, 0.7)
	pop(bar("3. Discard down to 10 cards", Vector2(80, y + 120), Vector2(560, 50), Color("#2f3866")), 3.1)
	move(hand[5], Vector2(270, 0), 3.4, 0.7)
	pop(label("Gifts go into their hand: give away what helps them least.", Vector2(60, 680), Vector2(600, 60), 22, UI.MUTED), 4.1)


func _rival() -> String:
	return Profile.face_name("illusionist")


func _call() -> void:
	var mt := _meter("H", Vector2(110, 10), 500, 52)
	pop(mt[0])
	_count_to(mt, 52, 61, 0.6, 0.6)
	pop(bold("61 in Hearts!", Vector2(40, 100), Vector2(640, 40), 28, GOLD), 1.3)
	var q := card(YQCardView, c(12, "H"), Vector2(270, 170), Vector2(180, 252), true)
	pop(q, 1.5)
	flip(q, c(12, "H"), 2.3)
	var crown := TextureRect.new()
	crown.texture = load("res://art/treasure-crown.png")
	crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crown.size = Vector2(110, 110)
	crown.position = Vector2(305, 110)
	crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(crown)
	pop(crown, 2.7)
	pop(bold("Yass Queen! You win!", Vector2(40, 440), Vector2(640, 50), 34), 2.9)
	pop(label("Calling uses your turn. Each climb past 60 in a suit earns one draw from the Queen pile.", Vector2(60, 510), Vector2(600, 80), 22, UI.MUTED), 3.3)


func _wrong() -> void:
	var q := card(YQCardView, c(12, "S"), Vector2(270, 0), Vector2(180, 252), true)
	pop(q)
	flip(q, c(12, "S"), 0.7)
	pop(bold("The Queen of Spades… but you built Hearts.", Vector2(20, 266), Vector2(680, 40), 24, UI.TEXT), 1.1)
	var keep := box(Vector2(30, 330), Vector2(310, 250), Color("#3a3050"))
	pop(keep, 1.6)
	var k1 := bold("KEEP HER", Vector2(50, 344), Vector2(270, 34), 24, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	fade_in(k1, 1.6)
	var k2 := label("She sits face up in front of you. Reach 60 in Spades and she rules.", Vector2(50, 384), Vector2(270, 190), 21, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	fade_in(k2, 1.6)
	var rel := box(Vector2(380, 330), Vector2(310, 250), Color("#3a3050"))
	pop(rel, 1.9)
	var r1 := bold("RELEASE HER", Vector2(400, 344), Vector2(270, 34), 24, PINK, HORIZONTAL_ALIGNMENT_LEFT)
	fade_in(r1, 1.9)
	var r2 := label("She goes to the Court. Anyone with 60 in Spades can summon her.", Vector2(400, 384), Vector2(270, 190), 21, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	fade_in(r2, 1.9)
	pop(label("To draw again: reach 60 in another suit, or drop below 60 and climb back.", Vector2(50, 610), Vector2(620, 70), 22, UI.MUTED), 2.4)


func _lure() -> void:
	label(_rival() + "'s land", Vector2(60, 0), Vector2(260, 28), 20, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	var q := card(YQCardView, c(12, "D"), Vector2(60, 36), Vector2(140, 196))
	pop(q)
	var theirs := bar(_rival() + ": 41 in Diamonds", Vector2(240, 80), Vector2(420, 50), Color("#3a3050"))
	pop(theirs, 0.3)
	var mine := _meter("D", Vector2(240, 300), 420, 48)
	pop(mine[0], 0.6)
	label("You", Vector2(60, 316), Vector2(160, 34), 24, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_count_to(mine, 48, 63, 1.2, 0.7)
	pop(bold("60+ and more than " + _rival() + ": she's yours!", Vector2(40, 390), Vector2(640, 40), 26, GOLD), 2.0)
	move(q, Vector2(60, 450), 2.4, 0.8)
	pop(label("Each suit has only 92 points. Hold enough of her suit and nobody can take her.", Vector2(60, 680), Vector2(600, 80), 22, UI.MUTED), 3.2)


class _Suit extends Control:
	var suit := "H"
	var color := Color.WHITE

	func _draw() -> void:
		SSCardView.suit_on(self, suit, size / 2, size.x * 0.45, color)
