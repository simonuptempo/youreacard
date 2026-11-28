extends SceneTree
## Online Dire Straights end to end: this Godot client is Ana, a scripted Ben joins her
## invite code (server/test/run_e2e.sh). Ana plays every turn on the real table (closing
## and reopening the game halfway through), makes her final pass, and sees the results.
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

## Play my turns on the table until the game ends (or `stop_after` of my moves).
func play(stop_after := -1) -> int:
	var moves := 0
	var waited := 0
	while table() != null and table().g.phase != "over":
		var sc = table()
		if not sc._my_turn():
			await create_timer(0.2).timeout
			waited += 1
			if waited > 900: break
			continue
		waited = 0
		if stop_after >= 0 and moves >= stop_after: return moves
		var g: DSState = sc.g
		var hi := 0
		for c in g.hands[0]: hi = maxi(hi, int(c["rank"]))
		if g.step == "take":
			await sc._take("down")
		else:
			sc._pick_value(hi)
			if sc._hand.get_node_or_null("ActionPop") == null:
				check(false, "the action button shows for step " + g.step)
				return moves
			if g.step == "final" and moves > 0:
				await shot("ds-online-final")
			await sc._confirm()
		moves += 1
		await until(func(): return table() == null or not (table()._animating or table()._busy), 10)
	return moves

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
	change_scene_to_file("res://games/dire_straights/scenes/main.tscn")
	await until(func(): return current_scene != null and current_scene.has_node("PlayOnline"))
	current_scene.get_node("PlayOnline").pressed.emit()
	await until(func(): return current_scene != null and current_scene.has_method("_show_invite"))
	var menu = current_scene
	await create_timer(1.0).timeout
	await shot("ds-online-home")
	menu._show_invite()
	check(await until(func(): return menu._invite_code != ""), "invite code made")
	var code: String = menu._invite_code
	print("A code ", code)
	FileAccess.open("/tmp/ds_code.txt", FileAccess.WRITE).store_string(code)
	check(await until(func(): return is_instance_valid(menu._overlay) and menu._answer < 0, 40), "Ben asks to join")
	await shot("ds-online-confirm")
	menu._set_answer(1)
	check(await until(func(): return table() != null and table().g != null), "the game opens")
	var sc = table()
	check(sc._online and sc.g.names.size() == 2 and sc.g.names[1] == "Ben", "online against Ben: %s" % [sc.g.names])
	check(sc.g.hands[0].size() == 20 and sc.g.hands[1].all(func(c): return int(c["rank"]) == 0), "Ana sees her 20 cards, not Ben's")
	await shot("ds-online-table")
	var n := await play(6)
	var id: String = sc._game_id
	# Close the game and open it again from the games list.
	sc._leave()
	await until(func(): return current_scene != null and current_scene.has_method("_open_game"))
	await create_timer(1.5).timeout
	await shot("ds-online-games")
	current_scene._open_game(id)
	check(await until(func(): return table() != null and table().g != null), "the game reopens")
	n += await play()
	var t = table()
	check(t != null and t.g.phase == "over", "the game ends")
	check(await until(func(): return t.get_node_or_null("Results") != null, 10), "results shown")
	check(t.g.hands[1].all(func(c): return int(c["rank"]) > 0), "Ben's hand is revealed at the end")
	await shot("ds-online-results")
	print("A moves %d, winners %s" % [n, t.g.winners])
	print("E2E %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(1 if fails else 0)
