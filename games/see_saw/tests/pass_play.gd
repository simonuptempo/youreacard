extends SceneTree
## Pass & Play through the real screens: hand-offs, same cards for both, equal turns, winner.
var fails := 0
var out := OS.get_environment("OUT")
func _initialize(): run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)
func shot(name: String):
	await create_timer(0.3).timeout
	if out == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
func button(screen: Node, prefix: String) -> Button:
	for n in screen.find_children("*", "Button", true, false):
		if n.is_visible_in_tree() and (n as Button).text.begins_with(prefix): return n
	return null
func texts(screen: Node) -> String:
	var t := ""
	for n in screen._layer.find_children("*", "Label", true, false): t += n.text + " | "
	return t
## Play one level for whoever holds the phone: answer right (or miss once).
func play_level(screen, miss: bool) -> Array:
	var go := button(screen, "Go!")
	go.pressed.emit()
	var dealt: Array = screen.g.cards.duplicate(true)
	screen._time_up()
	var first := true
	while screen.g.phase == "ask":
		var q: Dictionary = screen.g.question()
		var pick: int = (int(q["answer"]) + 1) % q["options"].size() if (miss and first) else int(q["answer"])
		first = false
		screen._pick(pick)
		if screen.g.phase == "ask": screen._build_question()
	return dealt
func run():
	SSPlay.pass_and_play("Ana", "Ben")
	var screen = load("res://games/see_saw/scenes/game.tscn").instantiate()
	root.add_child(screen)
	await create_timer(0.3).timeout
	check(screen.players.size() == 2 and screen.players[0].game_seed == screen.players[1].game_seed, "same seed")
	check("First up" in texts(screen) and "Ben, no peeking!" in texts(screen), "first hand-off: " + texts(screen))
	await shot("pass-handoff-first")
	button(screen, "I'm Ana").pressed.emit()
	await create_timer(0.1).timeout
	check(screen.g == screen.players[0] and "Ana" in screen._score_lbl.text, "Ana's turn")
	await shot("pass-ana-ready")
	var ana1 := play_level(screen, false)          # Ana clears Level 1
	check(button(screen, "Level cleared") == null, "no stray button")
	screen._advance()
	check("Pass to" in texts(screen) and "Ben" in texts(screen) and not ("of Spades" in texts(screen) or "of Hearts" in texts(screen)), "hand-off to Ben shows no cards")
	await shot("pass-handoff-ben")
	button(screen, "I'm Ben").pressed.emit()
	var ben1 := play_level(screen, false)          # Ben gets Ana's exact Level 1 cards
	check(str(ana1) == str(ben1), "same Level 1 cards: %s vs %s" % [ana1, ben1])
	screen._advance()
	# Ana misses three times in a row at Level 2 and lands; Ben keeps clearing levels.
	var rounds := 0
	var ana2: Array = []
	while screen.players[0].phase != "over" and rounds < 10:
		rounds += 1
		button(screen, "I'm Ana").pressed.emit()
		var a := play_level(screen, true)
		if rounds == 1: ana2 = a
		if screen.players[0].phase == "over":
			check(button(screen, "You landed") != null, "landed button")
			screen._advance()
			check("Ana landed!" in texts(screen), "Ana's landed panel")
			await shot("pass-ana-landed")
			var on := button(screen, "Pass to Ben")
			check(on != null, "pass to Ben after landing")
			on.pressed.emit()
		else:
			check(button(screen, "Pass to Ben") != null, "miss: pass to Ben")
			screen._advance()
		button(screen, "I'm Ben").pressed.emit()
		var b := play_level(screen, false)
		if rounds == 1: check(str(ana2) == str(b), "same Level 2 first-try cards")
		screen._advance()
	# Ana landed on her 4th turn; Ben's matching 4th turn: he survives, so he wins.
	check(screen._turns == [4, 4], "equal turns: %s" % [screen._turns])
	check("Ben wins!" in texts(screen), "Ben wins: " + texts(screen))
	await shot("pass-results")
	print("turns ", screen._turns, " · Ben level ", screen.players[1].level)
	screen.queue_free()
	await create_timer(0.2).timeout
	# Both land in the same round: points decide.
	SSPlay.pass_and_play("Ana", "Ben")
	var s2 = load("res://games/see_saw/scenes/game.tscn").instantiate()
	root.add_child(s2)
	await create_timer(0.2).timeout
	s2.players[0].points = 40; s2.players[1].points = 90
	for k in 3:
		button(s2, "I'm Ana").pressed.emit(); play_level(s2, true); s2._advance()
		if s2.players[0].phase == "over": button(s2, "Pass to Ben").pressed.emit()
		button(s2, "I'm Ben").pressed.emit(); play_level(s2, true); s2._advance()
		if s2.players[1].phase == "over": button(s2, "See who won").pressed.emit()
	check("Ben wins!" in texts(s2) and "points decide" in texts(s2), "both landed, points decide: " + texts(s2))
	# Main menu: the three ways to play, and the Pass & Play setup.
	var menu = load("res://games/see_saw/scenes/main.tscn").instantiate()
	root.add_child(menu)
	await create_timer(0.2).timeout
	await shot("menu")
	var setup: Control = menu.show_pass_setup()
	await shot("pass-setup")
	setup.get_node("Name1").text = "Mia"; setup.get_node("Name2").text = "Mia"
	setup.get_node("Start").pressed.emit()
	check(SSPlay.mode == "pass" and SSPlay.names == ["Mia", "Player 2"], "names: %s" % [SSPlay.names])
	if fails == 0: print("PASS AND PLAY OK: hand-offs, identical cards, equal turns, winners, setup")
	quit(1 if fails else 0)
