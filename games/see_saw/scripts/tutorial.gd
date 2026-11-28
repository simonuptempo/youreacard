extends GameTutorial
## How to Play See Saw, step by step with animations.

const BalanceArt := preload("res://scripts/tutorial_balance.gd")
const CARD := Vector2(150, 210)


func _init() -> void:
	game_name = "See Saw"
	accent = Color("#94c9bd")
	bg_color = Color("#152b30")
	panel_color = Color("#2a4148")
	menu_scene = "res://games/see_saw/scenes/main.tscn"
	play_scene = "res://games/see_saw/scenes/game.tscn"
	steps = [
		["LOOK. REMEMBER. ANSWER.", "Stay up on the seesaw as long as you can."],
		["1 · TAKE A GOOD LOOK", "Cards show for a few seconds, then turn face down."],
		["2 · ANSWER", "Questions about the cards' ranks, suits, order and faces."],
		["MISS? YOU SINK", "Each miss costs a counterweight. At zero, you land."],
		["EVERY LEVEL GETS HARDER", "Every two levels add a card, with less time to look."],
		["PLAY WITH FRIENDS", "Pass & Play on one phone, or challenge a friend with a code."],
		["MAKE THE CARDS YOURS", "Every card has a character. Put yourself on them!"],
	]


func _build_step(i: int) -> void:
	match i:
		0: _intro()
		1: _look()
		2: _answer()
		3: _sink()
		4: _harder()
		5: _friends()
		6: personalize(SSCardView, c(12, "H"), "you", "see_saw", "Tap a card to put yourself, your friends or your pets on it. Your faces and names show up in the questions!", "res://games/see_saw/scenes/tutorial.tscn")


## The game's seesaw, drawn large. Returns the holder (to pop in); the seesaw is its child.
func _seesaw(pos: Vector2, s: float, lives := 3) -> Control:
	var holder := Control.new()
	holder.position = pos
	holder.size = Vector2(214, 104) * s
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(holder)
	var m = BalanceArt.new()
	m.name = "Seesaw"
	m.size = Vector2(214, 104)
	m.scale = Vector2(s, s)
	m.lives = lives
	holder.add_child(m)
	return holder


func _intro() -> void:
	var m := _seesaw(Vector2(103, 60), 2.4)
	pop(m)
	pop(label("You sit on a seesaw held up by counterweights. Remember the cards, answer correctly, and climb level by level.", Vector2(60, 360), Vector2(600, 110), 24), 0.4)
	for k in 3:
		pop(bar(["Look", "Remember", "Answer"][k], Vector2(60 + k * 205, 520), Vector2(190, 60), [Color("#2f3866"), Color("#5b4a9e"), Color("#3fb56b")][k]), 0.8 + k * 0.3)


func _look() -> void:
	var cards := [c(7, "H"), c(12, "S"), c(3, "D")]
	var views: Array = []
	for k in 3:
		var v := card(SSCardView, cards[k], Vector2(70 + k * 200, 40), CARD)
		pop(v, k * 0.15)
		views.append(v)
	var timer_bg := UI.panel(Vector2(70, 290), Vector2(580, 18), Color(0, 0, 0, 0.3), 9)
	stage.add_child(timer_bg)
	var timer := UI.panel(Vector2(70, 290), Vector2(580, 18), UI.ACCENT, 9)
	stage.add_child(timer)
	var tw := tween()
	tw.tween_interval(0.5)
	tw.tween_property(timer, "size:x", 0.0, 2.5)
	label("Watch the order · example shown faster", Vector2(70, 316), Vector2(580, 30), 20, UI.MUTED)
	for k in 3:
		flip(views[k], cards[k], 3.1 + k * 0.1, true)
	pop(label("Then the cards turn face down. How much do you remember?", Vector2(60, 400), Vector2(600, 80), 24), 3.5)
	pop(label("Cards count left to right: 1st, 2nd, 3rd.", Vector2(60, 500), Vector2(600, 40), 22, UI.MUTED), 3.8)


func _answer() -> void:
	for k in 3:
		card(SSCardView, c(2, "S"), Vector2(150 + k * 150, 0), Vector2(120, 168), true)
	pop(bold("What was the 2nd card?", Vector2(40, 200), Vector2(640, 44), 30, UI.TEXT))
	var opts := ["7 of Hearts", "Queen of Spades", "3 of Diamonds"]
	var buttons: Array = []
	for k in 3:
		var b := bar(opts[k], Vector2(110, 270 + k * 80), Vector2(500, 64), Color("#2f3866"), Color.WHITE, 24)
		pop(b, 0.3 + k * 0.12)
		buttons.append(b)
	var right: Panel = buttons[1]
	var tw := tween()
	tw.tween_interval(1.4)
	tw.tween_callback(func(): right.add_theme_stylebox_override("panel", UI.box(Color("#3fb56b"), 10)))
	pop(bold("Correct! +10 × your level", Vector2(40, 530), Vector2(640, 40), 26, Color("#8fe3a0")), 1.6)
	pop(label("Clear a level: +50. Five right in a row: +100. After Levels 6, 8, 10…: a bonus question about the level before.", Vector2(60, 590), Vector2(600, 110), 22), 2.0)


func _sink() -> void:
	var holder := _seesaw(Vector2(103, 30), 2.4, 3)
	pop(holder)
	var m = holder.get_node("Seesaw")
	var tw := tween()
	tw.tween_interval(1.0)
	tw.tween_callback(func(): m.lives = 2)
	tw.tween_interval(1.0)
	tw.tween_callback(func(): m.lives = 1)
	var miss := bold("Miss!", Vector2(40, 290), Vector2(640, 40), 30, Color("#e5483d"))
	fade_in(miss, 0.9)
	pop(label("A miss shows you the right answer, then deals new cards at the same level. Get every question right to move up.", Vector2(60, 350), Vector2(600, 110), 23), 1.3)
	pop(label("Landed? Spend 250 points for a counterweight and keep going, or finish your run.", Vector2(60, 480), Vector2(600, 80), 23), 2.2)
	pop(bar("Lou's counterweight: an extra life at Levels 5, 8, 10 and up", Vector2(40, 600), Vector2(640, 70), Color("#ff9f43"), Color("#1b2038"), 21), 2.6)


func _harder() -> void:
	var rows := [[1, "Levels 1-2", "2 seconds"], [2, "Levels 3-4", "6 seconds"], [3, "Levels 5-6", "10, then 8"], [4, "Levels 7-8", "less time…"]]
	for k in rows.size():
		var y := 10 + k * 150
		pop(label(rows[k][1], Vector2(30, y + 30), Vector2(200, 34), 24, UI.ACCENT, HORIZONTAL_ALIGNMENT_LEFT), k * 0.3)
		pop(label(rows[k][2], Vector2(30, y + 66), Vector2(200, 30), 20, UI.MUTED, HORIZONTAL_ALIGNMENT_LEFT), k * 0.3)
		for j in int(rows[k][0]):
			pop(card(SSCardView, c(2, "S"), Vector2(240 + j * 110, y), Vector2(96, 134), true), k * 0.3 + j * 0.08)
	pop(label("Questions about the characters start at Level 7.", Vector2(60, 620), Vector2(600, 40), 22, UI.MUTED), 1.4)


func _friends() -> void:
	for k in 2:
		var portrait:=AvatarView.new()
		portrait.data={"portrait_path":"res://art/role-you.png" if k==0 else "res://art/role-trickster.png"}
		portrait.position=Vector2(180+k*210,20)
		portrait.size=Vector2(150,150)
		stage.add_child(portrait)
		pop(portrait,k*.2)
	label("YOU",Vector2(180,178),Vector2(150,30),18,UI.MUTED)
	label("YOUR FRIEND",Vector2(390,178),Vector2(150,30),18,UI.MUTED)
	pop(bar("ONE PHONE  ·  PASS & PLAY",Vector2(60,260),Vector2(600,56),Color("#4d887e")),.4)
	pop(label("Take turns, one level each, with the same cards and questions. No peeking! Whoever stays in the air wins; if you both land, points decide.",Vector2(60,345),Vector2(600,145),24),.6)
	pop(bar("PLAY ANYTIME  ·  CHALLENGE CODE",Vector2(60,550),Vector2(600,56),Color("#526b92")),.8)
	pop(label("Send a code to a friend. Play the same cards and questions whenever you like, then compare your scores.",Vector2(60,640),Vector2(600,120),24),1.0)
