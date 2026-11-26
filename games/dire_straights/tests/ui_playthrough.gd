extends SceneTree
## Dire Straights through the real table: whole games with 1-3 computer opponents,
## your moves by tapping (piles, value columns, the big button), sudden death, results.
var fails := 0
var finals := 0
var shots_taken := false
var out := OS.get_environment("OUT")
func _initialize(): run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)
func shot(name: String):
	await create_timer(0.35).timeout
	if out == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
func idle(sc) -> void:
	var t := Time.get_ticks_msec()
	while sc._busy and Time.get_ticks_msec() - t < 20000: await process_frame
## Your turn, played like a careful player would, but through the screen.
func my_turn(sc) -> void:
	var g: DSState = sc.g
	if g.step == "final":
		var fr := int(DSState.best_removal(g.hands[0])["rank"])
		sc._hand.get_node("Col%d" % fr).tapped.emit()
		var pop: Button = sc._hand.get_node_or_null("ActionPop")
		check(pop != null and pop.text.begins_with("Pass to "), "final pass button by the stack")
		finals += 1
		if finals == 1 and out != "":
			await shot("ds-final")
		pop.pressed.emit()
		await idle(sc)
		return
	var up := g.top_discard()
	var with_up: Array = g.hands[0].duplicate()
	with_up.append(up)
	var from := "up" if not up.is_empty() and DSState.best_removal(with_up)["score"] < DSState.score(g.hands[0])["score"] else "down"
	(sc._layer.get_node("FaceUp" if from == "up" else "Pile") as Control).tapped.emit(null)
	check(g.step == "pass", "took a card")
	for k in 2:
		var r := int(DSState.best_removal(g.hands[0])["rank"])
		var col: Control = sc._hand.get_node("Col%d" % r)
		col.tapped.emit()
		var pop: Button = sc._hand.get_node_or_null("ActionPop")
		check(sc._selected == r and pop != null, "picked a %d, button by the stack" % r)
		if k == 0 and pop != null:
			check(pop.text.begins_with("Pass to "), "pass button: " + pop.text)
			check(absf(pop.get_global_rect().get_center().x - col.get_global_rect().get_center().x) < 130 or pop.position.x <= 12 or pop.position.x >= 470, "button sits by the stack")
		if k == 1 and pop != null:
			check(pop.text == "Discard", "discard button: " + pop.text)
		if not shots_taken and k == 0 and out != "":
			shots_taken = true
			await shot("ds-pop")
		pop.pressed.emit()
	await idle(sc)
func run():
	root.get_node("Profile").birth_year = 1990
	var shots_done := false
	for n in [1, 2, 3]:
		DSPlay.opponents = n
		change_scene_to_file("res://games/dire_straights/scenes/game.tscn")
		await create_timer(0.3).timeout
		var sc = current_scene
		sc._speed = 0.0
		var g: DSState = sc.g
		check(g.players() == n + 1 and sc._chips.size() == n, "%d opponents" % n)
		var turns := 0
		while g.phase != "over" and turns < 60:
			turns += 1
			if g.turn == 0 and not sc._busy:
				if not shots_done and turns == 4 and n == 2:
					await shot("ds-midgame")
				await my_turn(sc)
			else:
				await idle(sc)
				await process_frame
			if g.phase == "sudden" and sc.get_node_or_null("Results") == null:
				for c in sc.get_children():
					if c is Control and c.get_child_count() > 2 and c.mouse_filter == Control.MOUSE_FILTER_STOP and c != sc._layer:
						pass
		check(g.phase == "over", "%d-opponent game over after %d turns" % [n, turns])
		check(g.round >= DSState.ROUNDS, "10 rounds")
		for p in g.players(): check(g.hands[p].size() == DSState.HAND, "20 cards at the end")
		await create_timer(0.2).timeout
		check(sc.get_node_or_null("Results") != null, "results shown")
		print("%d opponents: winners %s scores %s sudden %d" % [n, g.winners, g.scores(), g.sudden_rounds])
		if n == 2:
			await shot("ds-results")
	# Sudden death screen
	DSPlay.opponents = 2
	change_scene_to_file("res://games/dire_straights/scenes/game.tscn")
	await create_timer(0.3).timeout
	var s2 = current_scene
	s2.g.contenders = [0, 2]
	s2.g.phase = "sudden"
	s2._refresh()
	s2._sudden_death()
	await shot("ds-sudden")
	# Menu: choices stick
	change_scene_to_file("res://games/dire_straights/scenes/main.tscn")
	await create_timer(0.3).timeout
	check(current_scene.get_node("Play").accessibility_name.begins_with("Play against "), "Play names the opponent")
	await shot("ds-menu")
	var panel: Control = current_scene.show_settings()
	panel.get_node("Opponents3").pressed.emit()
	panel.get_node("ComputerHard").pressed.emit()
	check(DSPlay.opponents == 3 and DSPlay.level == "Hard", "settings choices")
	panel.get_node("Done").pressed.emit()
	await create_timer(0.4).timeout
	var label: String = current_scene.get_node("Play").accessibility_name
	check(label.ends_with("+ 2 more"), "Play names three opponents: " + label)
	current_scene.get_node("PlayOnline").pressed.emit()
	check(current_scene.get_node_or_null("OnlineSoon") != null, "online: coming soon")
	current_scene.get_node("Rules").pressed.emit()
	await shot("ds-rules")
	check(finals >= 3, "a final pass in every game (%d)" % finals)
	if fails == 0: print("DIRE STRAIGHTS UI OK: 2-4 players by tapping, final pass, results, sudden death, menu, rules")
	quit(1 if fails else 0)
