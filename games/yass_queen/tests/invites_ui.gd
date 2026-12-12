extends SceneTree
## Invites without waiting screens (server/test/run_invites_ui.sh): Ana makes a code and goes
## back to Your games; later Ben enters it and Ana lets him in from the list. Then Ben makes a
## code, Ana enters it and goes back to Your games; later Ben lets her in and she opens the game
## from the list.
var Online: Node
var fails := 0
var out := OS.get_environment("OUT")
func _initialize(): run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("A FAIL: ", what)
	else:
		print("A ok   ", what)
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
func find_text(n: Node, sub: String) -> Label:
	if n is Label and (n as Label).text.contains(sub) and (n as Label).is_visible_in_tree():
		return n
	for c in n.get_children():
		var f := find_text(c, sub)
		if f != null: return f
	return null
func find_button(n: Node, sub: String) -> Button:
	if n is Button and (n as Button).text.contains(sub) and (n as Button).is_visible_in_tree():
		return n
	for c in n.get_children():
		var f := find_button(c, sub)
		if f != null: return f
	return null
func row_button(l: Label, text: String) -> Button:
	for c in l.get_parent().get_children():
		if c is Button and (c as Button).text == text: return c
	return null
func menu(): return current_scene if current_scene != null and current_scene.has_method("_invite_rows") else null
func table(): return current_scene if current_scene != null and current_scene.has_method("_poll_once") else null

func run():
	var profile := root.get_node("Profile")
	profile.birth_year = 1990; profile.birth_month = 1
	profile.onboarded = true; profile.launch_checked = true
	Online = root.get_node("Online")
	var err: String = await Online.sign_in_guest("Ana")
	if err != "":
		print("INVITES UI FAILED (no server)")
		quit(1)
		return
	change_scene_to_file("res://games/yass_queen/scenes/online.tscn")
	await until(func(): return menu() != null)
	await create_timer(1.0).timeout
	# 1. Ana invites, then leaves the code screen.
	menu()._show_invite()
	check(await until(func(): return menu()._invite_code != ""), "invite code made")
	var code: String = menu()._invite_code
	check(find_text(menu(), "You can leave this screen") != null, "the code screen says you can leave")
	menu()._show_home()
	check(await until(func(): return find_text(menu(), "Your code %s" % code) != null, 10), "Your games lists the code, waiting")
	await shot("inv-1-waiting")
	FileAccess.open("/tmp/yqi_code.txt", FileAccess.WRITE).store_string(code)
	# Ben enters it a little later; the list picks it up on its own.
	check(await until(func(): return find_text(menu(), "Ben wants to join") != null, 30), "Ben's request shows in Your games")
	await shot("inv-2-request")
	row_button(find_text(menu(), "Ben wants to join"), "Let in").pressed.emit()
	check(await until(func(): return table() != null and table().g != null, 15), "letting him in opens the game")
	check(table().g.names[1] == "Ben", "against Ben")
	table()._leave()
	await until(func(): return menu() != null)
	# 2. Ben invites; Ana enters the code, then goes back to Your games.
	check(await until(func(): return FileAccess.file_exists("/tmp/yqi_code2.txt"), 20), "Ben made a code")
	var code2 := FileAccess.get_file_as_string("/tmp/yqi_code2.txt").strip_edges()
	await create_timer(0.5).timeout
	menu()._join(code2, "Ana")
	check(await until(func(): return find_text(menu(), "You can close this screen") != null, 10), "the waiting screen says you can close it")
	await shot("inv-3-asked")
	menu()._show_home()
	check(await until(func(): return find_text(menu(), "Waiting for Ben to let you in") != null, 10), "Your games shows: waiting for Ben")
	await shot("inv-4-waiting-for-ben")
	FileAccess.open("/tmp/yqi_ready.txt", FileAccess.WRITE).store_string("go")
	# Once Ben lets her in, the invite drops off the list and the game itself shows up.
	check(await until(func(): return find_button(menu(), "vs Ben") != null and find_text(menu(), "Waiting for Ben") == null, 30), "when Ben lets her in, the game is in the list (and the invite is gone)")
	await shot("inv-5-let-in")
	find_button(menu(), "vs Ben").pressed.emit()
	check(await until(func(): return table() != null and table().g != null, 15), "the game opens from the list")
	print("INVITES UI %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(1 if fails else 0)
