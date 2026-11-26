extends SceneTree
## Online challenge end to end: this Godot client is Ana, a scripted Ben joins her code
## (server/test/run_e2e.sh). Ana makes a challenge, plays her run on the real screens
## (closing and reopening the game halfway), sends it, and sees who won.
var Online: Node
var fails := 0
var out := OS.get_environment("OUT")
func _initialize(): run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("A FAIL: ", what)
func shot(name: String):
	await create_timer(0.4).timeout
	if out == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
func until(cond: Callable, secs := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t > secs * 1000: return false
		await process_frame
	return true
func labels(n: Node) -> String:
	var t := ""
	for l in n.find_children("*", "Label", true, false):
		if l.is_visible_in_tree(): t += l.text + " | "
	return t
## Play on the real game screen until it leaves for the online screen (or `stop_after` moves).
func play(stop_after := -1) -> void:
	var k := 0
	while current_scene != null and current_scene.has_method("_go"):
		var sc = current_scene
		var g: SeeSaw = sc.g
		if stop_after >= 0 and g.moves.size() >= stop_after and g.phase == "ask": return
		match g.phase:
			"ready": sc._go()
			"show": sc._time_up()
			"ask":
				var q: Dictionary = g.question()
				k += 1
				sc._pick(q["answer"] if k % 3 != 0 else (int(q["answer"]) + 1) % q["options"].size())
				if g.phase == "ask": sc._build_question()
				elif g.phase != "over": sc._advance()
				else:
					sc._advance()
					await shot("ch-landed")
					sc._finish_run()
					await process_frame
					return
			"between": sc._advance()
		await process_frame
func run():
	var profile := root.get_node("Profile")
	profile.birth_year = 1990; profile.birth_month = 1
	Online = root.get_node("Online")
	var err: String = await Online.sign_in_guest("Ana")
	check(err == "", "guest sign-in: " + err)
	change_scene_to_file("res://games/see_saw/scenes/main.tscn")
	await until(func(): return current_scene != null and current_scene.has_node("Challenge"))
	current_scene.get_node("Challenge").pressed.emit()
	await until(func(): return current_scene != null and current_scene.has_method("_show_create"))
	var sc = current_scene
	check(await until(func(): return "No challenges yet" in labels(sc)), "home loaded: " + labels(sc))
	await shot("ch-home")
	sc._show_create()
	check(await until(func(): return sc._code != "" and "Play your run" in str(sc.find_children("*", "Button", true, false).map(func(b): return b.text))), "challenge made")
	var code: String = sc._code
	print("A code ", code)
	await shot("ch-code")
	sc._play(code)
	check(await until(func(): return current_scene != null and current_scene.has_method("_go")), "game opened")
	check(SSPlay.mode == "online" and SSPlay.online_code == code, "online mode")
	await play(9)
	var mid: SeeSaw = current_scene.g
	var mid_state := [mid.level, mid.points, mid.lives, mid.moves.size()]
	await shot("ch-playing")
	# Close the game and come back: the run picks up where it was, on the same question.
	change_scene_to_file("res://games/see_saw/scenes/game.tscn")
	await until(func(): return current_scene != null and current_scene.has_method("_go") and current_scene.g != mid)
	var back: SeeSaw = current_scene.g
	check([back.level, back.points, back.lives, back.moves.size()] == mid_state and back.phase == "ask", "resumed %s vs %s (%s)" % [[back.level, back.points, back.lives, back.moves.size()], mid_state, back.phase])
	await play()
	check(await until(func(): return current_scene != null and current_scene.has_method("_send_run")), "back at challenges")
	sc = current_scene
	check(await until(func(): return "Hasn't played yet" in labels(sc)), "score sent: " + labels(sc))
	check(SSPlay.saved_moves(code).is_empty() and SSPlay.submit_code == "", "saved run cleared")
	await shot("ch-sent")
	var f := FileAccess.open("/tmp/ss_code.txt", FileAccess.WRITE)
	f.store_string(code); f.close()
	check(await until(func(): return FileAccess.file_exists("/tmp/ss_b_done.txt"), 30.0), "Ben played")
	var ben_points := int(FileAccess.get_file_as_string("/tmp/ss_b_done.txt"))
	sc._show_challenge(code)
	check(await until(func(): return "vs Ben" in labels(sc) and ("won" in labels(sc) or "tie" in labels(sc))), "result shown: " + labels(sc))
	check(("%d points" % ben_points) in labels(sc), "Ben's score shown")
	await shot("ch-result")
	print("A result: ", labels(sc).substr(0, 200))
	sc._show_home()
	check(await until(func(): return "Ben" in str(sc.find_children("*", "Button", true, false).map(func(b): return b.text))), "listed at home")
	await shot("ch-list")
	print("E2E %s" % ("OK" if fails == 0 else "FAILED"))
	quit(1 if fails else 0)
