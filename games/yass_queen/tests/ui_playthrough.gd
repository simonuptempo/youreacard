extends SceneTree
## Yass Queen by tapping: menu, then whole games at 1-3 opponents (draw, keep, give,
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
		while g.phase == "play" and my_turns < 200:
			await idle(sc)
			if g.phase != "play":
				break
			if g.turn != 0:
				await process_frame
				continue
			my_turns += 1
			if g.can_call(0):
				check(sc._layer.get_node("QueenFrame").visible, "the Queen pile blinks when you can call")
				calls += 1
				sc._layer.get_node("QueenPile").tapped.emit(null)
				await idle(sc)
				var wq = sc.get_node_or_null("WrongQueen")
				if wq != null:
					wrongs += 1
					if n == 2 and wrongs == 1:
						await shot("yq-wrong-queen")
					var k: bool = g.bot_keep_queen(0, 1.0)
					wq.get_node("KeepQueen" if k else "ReleaseQueen").pressed.emit()
					await process_frame
				continue
			check(sc._layer.get_node("DrawFrame").visible, "step 1: the draw pile blinks")
			check(sc._prompt.text == "Step 1: Draw two cards", "step 1 prompt: " + sc._prompt.text)
			sc._layer.get_node("Pile").tapped.emit(null)
			await idle(sc)
			check(g.step == "keep" and sc._choice.get_node_or_null("Drawn0") != null, "two cards to choose from")
			if n == 2 and my_turns == 1:
				await shot("yq-keep")
			sc._choice.get_node("Drawn%d" % g.bot_keep(0, 1.0)).tapped.emit(null)
			await idle(sc)
			check(g.step == "give" and sc._layer.get_node("ChipFrame").visible, "step 3: give, opponents blink")
			if n == 2 and my_turns == 1:
				await shot("yq-give")
			var to: int = g.bot_give(0, 1.0)
			sc._chips[to - 1].tapped.emit()
			await idle(sc)
			if g.step == "discard" and g.turn == 0:
				check(sc._layer.get_node("HandFrame").visible and sc._prompt.text == "Step 4: Discard one card", "step 4 prompt")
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
			if n == 3 and my_turns == 4:
				await shot("yq-midgame-4p")
		check(g.phase == "over", "%d-opponent game over (%d turns, %d calls)" % [n, my_turns, calls])
		await create_timer(0.1).timeout
		check(sc.get_node_or_null("Results") != null, "results shown")
		for p in g.players():
			check(g.hands[p].size() == YQState.HAND or g.hands[p].size() == YQState.HAND + 1, "hand sizes")
		await shot("yq-results-%d" % n)
		print("%d opponents: winner %s by %s after %d of your turns (%d calls, %d wrong queens)" % [n, g.names[g.winner], g.how, my_turns, calls, wrongs])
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
		s3._choice.get_node("Drawn0").tapped.emit(null)
		await idle(s3)
		s3._chips[0].tapped.emit()
		await idle(s3)
		if g3.step == "discard":
			s3._cols.get_node("Card%d" % g3.bot_discard(0, 1.0)).tapped.emit(null)
			s3._cols.get_node("DiscardPop").pressed.emit()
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
