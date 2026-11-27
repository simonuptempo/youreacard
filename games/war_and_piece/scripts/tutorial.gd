extends GameTutorial
## How to Play War and Piece, step by step with animations.

const CARD := Vector2(132, 185)
const SMALL := Vector2(96, 134)


func _init() -> void:
	game_name = "War and Piece"
	menu_scene = "res://games/war_and_piece/scenes/main.tscn"
	play_scene = "res://games/war_and_piece/scenes/game.tscn"
	steps = [
		["WIN CARDS. BUILD SETS.", "Collect the most of the 13 sets."],
		["1 · WAR", "Both flip a card. The higher card takes both. Ace is highest."],
		["TIE? GO TO WAR!", "Each adds 3 face-down + 1 face-up. Higher card takes the whole pile."],
		["2 · PIECE TOGETHER SETS", "When a deck runs out, Piece begins. Four suits of one rank make a set."],
		["TAKE A HEIST", "Steal a missing suit from a stack. Shields block one heist."],
		["KEEP GOING TO WIN", "War, then Piece, until all 13 sets are banked. Most sets wins!"],
	]


func _build_step(i: int) -> void:
	match i:
		0: _intro()
		1: _war()
		2: _tie()
		3: _piece()
		4: _heist()
		5: _finish()


## The deck splits in two: half for you, half for your opponent.
func _intro() -> void:
	for k in 10:
		var v := card(WarCardView, c(2, "S"), Vector2(294, 300), CARD, true)
		var mine := k % 2 == 0
		move(v, Vector2(120 + (k / 2) * 6, 470 - (k / 2) * 6) if mine else Vector2(470 + (k / 2) * 6, 40 - (k / 2) * 6), 0.2 + k * 0.12, 0.45)
	label("Your deck", Vector2(80, 680), Vector2(260, 30), 20, UI.MUTED)
	label("Your opponent's deck", Vector2(400, 240), Vector2(300, 30), 20, UI.MUTED)
	pop(label("The deck is split in two. First you play War to win cards, then Piece to turn them into sets.", Vector2(60, 740), Vector2(600, 100), 23), 1.5)


## Both flip; the higher card wins the pair.
func _war() -> void:
	label("Opponent", Vector2(260, 0), Vector2(200, 30), 22, UI.MUTED)
	label("You", Vector2(260, 470), Vector2(200, 30), 22, UI.MUTED)
	var theirs := card(WarCardView, c(13, "H"), Vector2(294, 40), CARD, true)
	var mine := card(WarCardView, c(9, "S"), Vector2(294, 270), CARD, true)
	flip(theirs, c(13, "H"), 0.5)
	flip(mine, c(9, "S"), 0.8)
	var win := bold("King beats 9. Your opponent takes both.", Vector2(40, 520), Vector2(640, 40), 28)
	fade_in(win, 1.4)
	move(theirs, Vector2(560, 40), 2.2)
	move(mine, Vector2(560, 50), 2.3)
	pop(label("Ace is the highest card, then K, Q, J, 10 down to 2.", Vector2(60, 600), Vector2(600, 70), 23), 2.8)


## A tie means war: three face down, one face up, winner takes all.
func _tie() -> void:
	var theirs := card(WarCardView, c(7, "C"), Vector2(60, 40), SMALL)
	var mine := card(WarCardView, c(7, "D"), Vector2(60, 330), SMALL)
	pop(theirs)
	pop(mine, 0.1)
	var tie := bold("Tie!", Vector2(60, 200), Vector2(96, 40), 30, Color("#ffb399"))
	fade_in(tie, 0.4)
	var all: Array = [theirs, mine]
	for k in 3:
		var a := card(WarCardView, c(2, "S"), Vector2(180 + k * 70, 40), SMALL, true)
		var b := card(WarCardView, c(2, "S"), Vector2(180 + k * 70, 330), SMALL, true)
		pop(a, 0.8 + k * 0.2)
		pop(b, 0.9 + k * 0.2)
		all.append_array([a, b])
	var up_theirs := card(WarCardView, c(4, "H"), Vector2(420, 40), SMALL, true)
	var up_mine := card(WarCardView, c(11, "S"), Vector2(420, 330), SMALL, true)
	pop(up_theirs, 1.6)
	pop(up_mine, 1.7)
	flip(up_theirs, c(4, "H"), 2.0)
	flip(up_mine, c(11, "S"), 2.2)
	all.append_array([up_theirs, up_mine])
	var win := bold("Your Jack wins the whole pile!", Vector2(40, 480), Vector2(640, 40), 28)
	fade_in(win, 2.6)
	for k in all.size():
		move(all[k], Vector2(570 + (k % 3) * 4, 330 - (k % 3) * 4), 3.2 + k * 0.04, 0.5)
	pop(label("Tie again? Another war!", Vector2(60, 560), Vector2(600, 40), 23), 3.8)


## Four suits of one rank come together into a set, which banks automatically.
func _piece() -> void:
	var suits := ["S", "H", "D", "C"]
	var views: Array = []
	for k in 4:
		var v := card(WarCardView, c(8, suits[k]), Vector2(40 + k * 165, 30), CARD)
		pop(v, k * 0.15)
		views.append(v)
	for k in 4:
		move(views[k], Vector2(294 + k * 10, 230 + k * 8), 1.2 + k * 0.12, 0.5)
	var set_l := bold("A set of 8s!", Vector2(40, 470), Vector2(640, 40), 30, Color("#7cdbca"))
	fade_in(set_l, 2.0)
	pop(label("Your won cards become your hand. Complete sets bank automatically and are safe for good.", Vector2(60, 540), Vector2(600, 100), 23), 2.3)


## Steal the suit you're missing from someone's stack.
func _heist() -> void:
	label("Their stack", Vector2(60, 0), Vector2(300, 30), 20, UI.MUTED)
	label("Your stack", Vector2(60, 300), Vector2(300, 30), 20, UI.MUTED)
	var theirs_a := card(WarCardView, c(10, "H"), Vector2(60, 40), SMALL)
	var theirs_b := card(WarCardView, c(10, "C"), Vector2(110, 40), SMALL)
	var mine_a := card(WarCardView, c(10, "S"), Vector2(60, 340), SMALL)
	var mine_b := card(WarCardView, c(10, "D"), Vector2(110, 340), SMALL)
	for k in 4:
		pop([theirs_a, theirs_b, mine_a, mine_b][k], k * 0.1)
	var tap := bold("Tap a stack, choose a missing suit…", Vector2(250, 80), Vector2(440, 40), 22, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	fade_in(tap, 0.8)
	move(theirs_a, Vector2(160, 340), 1.6, 0.7)
	var got := bold("…and it's yours!", Vector2(250, 380), Vector2(440, 40), 26, UI.ACCENT, HORIZONTAL_ALIGNMENT_LEFT)
	fade_in(got, 2.3)
	pop(label("Heists go Trailing → Leading → Trailing: whoever has fewer sets steals first.", Vector2(60, 520), Vector2(600, 70), 22), 2.6)
	var shield := box(Vector2(60, 620), Vector2(600, 150), Color("#2b3f55"))
	pop(shield, 3.0)
	fade_in(label("SHIELDS", Vector2(80, 632), Vector2(560, 30), 20, Color("#7cdbca"), HORIZONTAL_ALIGNMENT_LEFT), 3.1)
	var sl := label("Two shields slip into hands during War. A shield blocks one heist automatically, then it's gone.", Vector2(80, 666), Vector2(560, 100), 22, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	fade_in(sl, 3.1)


## War, then Piece, then War again, until every set is banked.
func _finish() -> void:
	var phases := ["War", "Piece", "War", "Piece", "…"]
	for k in phases.size():
		pop(bar(phases[k], Vector2(30 + k * 134, 20), Vector2(124, 56), Color("#2f3866") if k % 2 == 0 else Color("#3fb56b")), k * 0.2)
	pop(bold("13 sets", Vector2(40, 120), Vector2(640, 60), 44), 1.1)
	pop(label("The game ends when all 13 sets are banked, not when someone reaches seven. Whoever has the most sets wins.", Vector2(60, 190), Vector2(600, 100), 23), 1.3)
	var v := card(WarCardView, c(11, "S"), Vector2(260, 330), Vector2(200, 280))
	pop(v, 1.6)
	pop(label("Every card has a character. Put yourself, your friends and your pets on them in My Cards.", Vector2(60, 630), Vector2(600, 90), 23), 1.9)
