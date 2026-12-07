extends SceneTree
## Online Yass Queen end to end: this Godot client is Ana, a scripted Ben joins her invite
## code (server/test/run_e2e.sh). Ana plays every turn on the real table (draw, give,
## discard, call, keep or release; closing and reopening halfway), and sees the results.
var Online: Node
var fails := 0
var out := OS.get_environment("OUT")
func _initialize(): run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("A FAIL: ", what)
func shot(name: String):
	await create_timer(0.3).timeout
	if out == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
func until(cond: Callable, secs := 30.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t > secs * 1000: return false
		await process_frame
	return true
func table(): return current_scene if current_scene != null and current_scene.has_method("_poll_once") else null

## The card that helps my suit least (to give away or discard).
func worst(g: YQState) -> int:
	var t := g.target(0)
	var best: Dictionary = g.hands[0][0]
	var key := INF
	for c in g.hands[0]:
		if g.step == "give" and not g.can_give(0, 1, int(c["id"])):
			continue      # no returns
		var k: float = (100.0 + int(c["rank"])) if c["suit"] == t else -float(c["rank"])
		if k < key:
			key = k
			best = c
	return int(best["id"])

func play(stop_after := -1) -> Array:
	var moves := 0
	var calls := 0
	var waited := 0
	while table() != null and table().g.phase != "over":
		var sc = table()
		if not sc._my_turn():
			await create_timer(0.2).timeout
			waited += 1
			if waited > 900: break
			continue
		waited = 0
		if stop_after >= 0 and moves >= stop_after and sc.g.step == "start": return [moves, calls]
		var g: YQState = sc.g
		if g.can_call(0):          # any time in the turn, even right after drawing
			calls += 1
			await sc._call()
			moves += 1
			await until(func(): return table() == null or not (table()._animating or table()._busy), 10)
			continue
		match g.step:
			"start":
				await sc._draw_cards()
			"give":
				sc._pick(worst(g))
				if sc._cols.get_node_or_null("GivePop1") == null:
					check(false, "a Give button shows")
					return [moves, calls]
				await sc._give_to(1)
			"discard":
				sc._pick(worst(g))
				await sc._discard()
		moves += 1
		await until(func(): return table() == null or not (table()._animating or table()._busy), 10)
	return [moves, calls]

func run():
	var profile := root.get_node("Profile")
	profile.birth_year = 1990; profile.birth_month = 1
	profile.onboarded = true; profile.launch_checked = true
	Online = root.get_node("Online")
	var err: String = await Online.sign_in_guest("Ana")
	check(err == "", "guest sign-in: " + err)
	if err != "":
		print("E2E FAILED (no server)")
		quit(1)
		return
	change_scene_to_file("res://games/yass_queen/scenes/main.tscn")
	await until(func(): return current_scene != null and current_scene.has_node("PlayOnline"))
	current_scene.get_node("PlayOnline").pressed.emit()
	await until(func(): return current_scene != null and current_scene.has_method("_show_invite"))
	var menu = current_scene
	await create_timer(1.0).timeout
	menu._show_invite()
	check(await until(func(): return menu._invite_code != ""), "invite code made")
	var code: String = menu._invite_code
	print("A code ", code)
	FileAccess.open("/tmp/yq_code.txt", FileAccess.WRITE).store_string(code)
	check(await until(func(): return is_instance_valid(menu._overlay) and menu._answer < 0, 40), "Ben asks to join")
	menu._set_answer(1)
	check(await until(func(): return table() != null and table().g != null), "the game opens")
	var sc = table()
	check(sc._online and sc.g.names.size() == 2 and sc.g.names[1] == "Ben", "online against Ben: %s" % [sc.g.names])
	check(sc.g.hands[0].size() == 10 and sc.g.hands[1].all(func(c): return int(c["rank"]) == 0), "Ana sees her 10 cards, not Ben's")
	check(sc.g.queens.size() == 4, "4 queens in the pile")
	await shot("yq-online-table")
	var a: Array = await play(8)
	var id: String = sc._game_id
	sc._leave()
	await until(func(): return current_scene != null and current_scene.has_method("_open_game"))
	await create_timer(1.5).timeout
	await shot("yq-online-games")
	current_scene._open_game(id)
	check(await until(func(): return table() != null and table().g != null), "the game reopens")
	var b: Array = await play()
	var t = table()
	check(t != null and t.g.phase == "over", "the game ends")
	check(await until(func(): return t.get_node_or_null("Results") != null, 10), "results shown")
	var rec_ok := await until(func(): return t.get_node("Results").find_child("GameRecord", true, false) != null, 10)
	check(rec_ok, "results show your record against Ben")
	if rec_ok:
		var txt: String = t.get_node("Results").find_child("GameRecord", true, false).text
		check(txt == "Yass Queen: You 1 – 0 Ben" or txt == "Yass Queen: You 0 – 1 Ben", "record line: " + txt)
	await shot("yq-online-results")
	print("A moves %d, calls %d, winner %d by %s" % [a[0] + b[0], a[1] + b[1], t.g.winner, t.g.how])
	print("E2E %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(1 if fails else 0)
