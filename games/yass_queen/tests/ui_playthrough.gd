extends SceneTree
## Yass Queen by tapping: menu, then whole games at 1-3 opponents (draw, give,
## discard, call a queen, keep or release a wrong one), results; plus a few animated turns.
## Set OUT=<folder> to save screenshots.
var fails := 0
var out := OS.get_environment("OUT")

func _initialize(): run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)

func shot(n: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func idle(sc) -> void:
	var t0 := Time.get_ticks_msec()
	while (sc._busy or sc._animating) and Time.get_ticks_msec() - t0 < 20000:
		await process_frame

func run():
	var pr = root.get_node("Profile")
	pr.birth_year = 1990; pr.onboarded = true; pr.launch_checked = true
	var YQP = load("res://games/yass_queen/scripts/yq_play.gd")
	change_scene_to_file("res://games/yass_queen/scenes/main.tscn")
	await create_timer(0.4).timeout
	check(current_scene.get_node_or_null("Play") != null and current_scene.get_node_or_null("Title").text == "Yass Queen", "menu")
	await shot("yq-menu")
	var rules = current_scene.rules_overlay(current_scene)
	await shot("yq-rules")
	rules.queue_free()
	for n in [1, 2, 3]:
		YQP.opponents = n
		change_scene_to_file("res://games/yass_queen/scenes/game.tscn")
		await create_timer(0.3).timeout
		var sc = current_scene
		sc._speed = 0.0
		var g = sc.g
		var my_turns := 0
		var calls := 0
		var wrongs := 0
		var mid_calls := 0
		var sure_seen := 0
		var no_returns := 0
		while g.phase == "play" and my_turns < 200:
			await idle(sc)
			if g.phase != "play":
				break
			if g.turn != 0:
				await process_frame
				continue
			my_turns += 1
			if g.can_call(0):
				check(sc._layer.get_node("QueenFrame").visible or sc._layer.get_node("SureFrame").visible, "the Queen pile (or a queen to claim) blinks when you can call")
				if sc._layer.get_node("SureFrame").visible:
					sure_seen += 1
					check(sc._prompt.text.begins_with("Steal") or sc._prompt.text.begins_with("Summon"), "sure-win prompt: " + sc._prompt.text)
				calls += 1
				sc._layer.get_node("QueenPile").tapped.emit(null)
				await idle(sc)
				if g.phase == "play":
					wrongs += 1
					check(not g.held[0].is_empty() and sc._layer.get_node("MyQueen").visible, "a wrong queen is yours automatically")
					check(sc.get_node_or_null("WrongQueen") == null, "no keep-or-release question")
					if n == 2 and wrongs == 1:
						await shot("yq-wrong-queen")
				continue
			if g.step == "start":
				check(sc._layer.get_node("DrawFrame").visible, "step 1: the draw pile blinks")
				check(sc._prompt.text == "Step 1: Draw two cards", "step 1 prompt: " + sc._prompt.text)
				sc._layer.get_node("Pile").tapped.emit(null)
				await idle(sc)
				if g.phase != "play":
					check(g.how == "crowned" and sc.get_node_or_null("Results") != null, "drew into 60 in your queen's suit: crowned at once")
					break
				check(g.step == "give" and (sc._layer.get_node("HandFrame").visible or sc._layer.get_node("SureFrame").visible), "step 2: give, your cards blink (or a queen you can claim)")
				if g.can_call(0):
					check((sc._layer.get_node("QueenFrame").visible and sc._prompt.text.contains("Tap the Queen pile")) or sc._layer.get_node("SureFrame").visible, "crossed 60 mid-turn: the Queen pile blinks")
					mid_calls += 1
					continue
			if g.phase == "play" and g.step == "give":
				check(sc._prompt.text.begins_with("Step 2: Give one card to"), "step 2 prompt: " + sc._prompt.text)
				if not g.gifts[0].is_empty():
					var back: int = int(g.gifts[0].keys()[0])
					sc._cols.get_node("Card%d" % back).tapped.emit(null)
					var giver: int = int(g.gifts[0][g.gifts[0].keys()[0]])
					check(sc._cols.get_node_or_null("GivePop%d" % giver) == null, "no returns: no Give-back button on the card you were just given")
					if g.players() == 2:
						check(sc._cols.get_node_or_null("NoReturn") != null, "no returns: the card says why")
					if n == 1 and no_returns == 0:
						await shot("yq-no-returns")
					no_returns += 1
					sc._pick(back)
				var gv: Array = g.bot_give(0, 1.0)
				sc._cols.get_node("Card%d" % gv[1]).tapped.emit(null)
				var gp = sc._cols.get_node_or_null("GivePop%d" % gv[0])
				check(gp != null, "a Give button per opponent by the card")
				if n == 2 and my_turns == 1:
					await shot("yq-give")
				if gp == null:
					break
				gp.pressed.emit()
				await idle(sc)
			while g.phase == "play" and g.step == "discard" and g.turn == 0 and not g.can_call(0):
				check(sc._prompt.text.begins_with("Step 3: Discard"), "step 3 prompt: " + sc._prompt.text)
				var id: int = g.bot_discard(0, 1.0)
				sc._cols.get_node("Card%d" % id).tapped.emit(null)
				var pop = sc._cols.get_node_or_null("DiscardPop")
				check(pop != null, "discard button by the card")
				if n == 2 and my_turns == 2:
					await shot("yq-discard")
				if pop == null:
					break
				pop.pressed.emit()
				await idle(sc)
			if not g.held[0].is_empty():
				check(sc._layer.get_node("MyQueen").visible, "your kept queen is face up by the piles")
				var safe_t: String = sc._layer.get_node("QueenSafe/Text").text
				check(sc._layer.get_node("QueenSafe").visible and safe_t.begins_with("Safe unless someone"), "how safe your queen is: " + safe_t)
				if n == 1:
					await shot("yq-my-queen")
			if n == 3 and my_turns == 4:
				await shot("yq-midgame-4p")
		check(g.phase == "over", "%d-opponent game over (%d turns, %d calls)" % [n, my_turns, calls])
		await create_timer(0.1).timeout
		check(sc.get_node_or_null("Results") != null, "results shown")
		for p in g.players():
			check(g.hands[p].size() >= YQState.HAND, "hand sizes")
		await shot("yq-results-%d" % n)
		print("%d opponents: winner %s by %s after %d of your turns (%d calls, %d mid-turn, %d wrong queens, %d no-returns)" % [n, g.names[g.winner], g.how, my_turns, calls, mid_calls, wrongs, no_returns])
	# Animated: a couple of real turns with cards flying.
	YQP.opponents = 2
	change_scene_to_file("res://games/yass_queen/scenes/game.tscn")
	await create_timer(0.3).timeout
	var s3 = current_scene
	s3._speed = 0.4
	var g3 = s3.g
	for t in 2:
		s3._layer.get_node("Pile").tapped.emit(null)
		await idle(s3)
		var gv3: Array = g3.bot_give(0, 1.0)
		s3._cols.get_node("Card%d" % gv3[1]).tapped.emit(null)
		s3._cols.get_node("GivePop%d" % gv3[0]).pressed.emit()
		await idle(s3)
		while g3.step == "discard" and g3.turn == 0:
			s3._cols.get_node("Card%d" % g3.bot_discard(0, 1.0)).tapped.emit(null)
			s3._cols.get_node("DiscardPop").pressed.emit()
			await idle(s3)
		var t0 := Time.get_ticks_msec()
		var mid := false
		while (s3._busy or s3._animating or g3.turn != 0) and g3.phase == "play" and Time.get_ticks_msec() - t0 < 30000:
			if t == 0 and not mid and Time.get_ticks_msec() - t0 > 600:
				mid = true
				await shot("yq-bots")
			await process_frame
		check(g3.phase != "play" or (g3.turn == 0 and g3.step == "start"), "animated turns finished")
	if fails == 0:
		print("YASS QUEEN UI OK")
	quit(1 if fails else 0)
