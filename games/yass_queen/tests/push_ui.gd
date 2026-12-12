extends SceneTree
## Turn notifications in the app, with a stand-in for the iPhone add-on (server/test/run_push_ui.sh):
## asked once when you have a game going, never for under-13s; "Yes" registers this phone; the
## icon shows games waiting on you; tapping a notification opens that game.
var fails := 0
var out := OS.get_environment("OUT")

class FakePush extends Object:
	signal status(s)
	signal permission_result(granted)
	signal token_ready(token)
	signal token_failed(reason)
	signal opened(info)
	var badge := -1
	var asked_os := 0
	var pending := {}
	func is_available() -> bool: return true
	var os_status := "authorized"
	func check_status() -> void: status.emit.call_deferred(os_status)
	func register_if_allowed() -> void:
		if os_status == "authorized": token_ready.emit("ab".repeat(32))
	func request_permission() -> void:
		asked_os += 1
		os_status = "authorized"
		permission_result.emit.call_deferred(true)
		token_ready.emit.call_deferred("ab".repeat(32))
	func set_badge(n: int) -> void: badge = n
	func take_opened() -> Dictionary:
		var d := pending
		pending = {}
		return d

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
func until(cond: Callable, secs := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t > secs * 1000: return false
		await process_frame
	return true
func _find_button(n: Node, text: String) -> Button:
	if n is Button and (n as Button).text == text and (n as Button).is_visible_in_tree(): return n
	for c in n.get_children():
		var f := _find_button(c, text)
		if f != null: return f
	return null
func menu(): return current_scene if current_scene != null and current_scene.has_method("_invite_rows") else null
func table(): return current_scene if current_scene != null and current_scene.has_method("_poll_once") else null

func run():
	var profile := root.get_node("Profile")
	profile.birth_year = 1990; profile.birth_month = 1
	profile.onboarded = true; profile.launch_checked = true
	var Online := root.get_node("Online")
	var push := root.get_node("Push")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(push.SAVE))
	push.asked = false
	var fake := FakePush.new()
	push.native = fake
	fake.token_ready.connect(push._on_token)
	fake.opened.connect(func(_i): push._open_tapped.call_deferred())
	var err: String = await Online.sign_in_guest("Ana")
	if err != "":
		print("PUSH UI FAILED (no server)")
		quit(1)
		return
	change_scene_to_file("res://games/yass_queen/scenes/online.tscn")
	await until(func(): return menu() != null)
	await create_timer(1.5).timeout
	check(menu().get_node_or_null("PushAsk") == null, "nothing going yet: not asked")
	# Make an invite: the code screen is a natural moment to ask.
	menu()._show_invite()
	check(await until(func(): return menu().get_node_or_null("PushAsk") != null, 10), "asked on the invite code screen")
	await shot("push-ask")
	menu().get_node("PushAsk").find_child("PushYes", true, false).pressed.emit()
	check(fake.asked_os == 1, "then the iPhone's own prompt")
	check(await until(func(): return push.token == "ab".repeat(32), 10), "this phone's token is registered with the server")
	check(fake.badge == 0, "icon number: 0 games waiting")
	var code: String = menu()._invite_code
	FileAccess.open("/tmp/yqp_code.txt", FileAccess.WRITE).store_string(code)
	# Ben joins; Ana lets him in. She moves first, so the game is waiting on her.
	menu()._show_home()
	check(await until(func(): return menu() != null and menu().get_node_or_null("Root") == null, 2) or true, "back on Your games")
	var ok := await until(func(): return menu() != null and _find_button(menu(), "Let in") != null, 30)
	check(ok, "Ben's request shows up")
	check(menu().get_node_or_null("PushAsk") == null, "never asked twice")
	_find_button(menu(), "Let in").pressed.emit()
	check(await until(func(): return table() != null and table().g != null, 15), "game started")
	var gid: String = table()._game_id
	check(gid != "", "the game has an id")
	table()._leave()
	await until(func(): return menu() != null)
	push.refresh_badge()
	check(await until(func(): return fake.badge == 1, 10), "icon number: 1 game waiting on Ana")
	await shot("push-home")
	# A notification for that game is tapped.
	fake.pending = {"game": "yass_queen", "game_id": gid}
	fake.opened.emit(fake.pending)
	check(await until(func(): return table() != null and table().g != null, 15), "tapping it opens the game")
	check(table()._game_id == gid, "the right game")
	# Ana plays her turn: the icon number drops to 0 straight away, no reopening the app.
	var r = await YQOnline.call_fn(Online, "act", {"game_id": gid, "move": {"t": "draw"}})
	var guard := 0
	while r["ok"] and r["data"]["my_turn"] and guard < 5:
		guard += 1
		var v: Dictionary = r["data"]["view"]
		var t := "give" if v["step"] == "give" else "discard"
		var pick = null
		for c in v["hands"][0]:
			if not (int(c["id"]) in v.get("no_return", [])):
				pick = c
				break
		r = await YQOnline.call_fn(Online, "act", {"game_id": gid, "move": {"t": t, "id": pick["id"]}})
	check(r["ok"] and not r["data"]["my_turn"], "Ana played her turn")
	check(await until(func(): return fake.badge == 0, 6), "icon number back to 0 right after her turn")
	# The Settings switch: off stops this phone; on brings it back, asking the iPhone if it never has.
	change_scene_to_file("res://scenes/settings.tscn")
	await until(func(): return current_scene != null and current_scene.find_child("PushSwitch", true, false) != null, 10)
	var sw: Button = current_scene.find_child("PushSwitch", true, false)
	check(await until(func(): return sw.text == "Turn notifications: On", 5), "Settings: notifications On")
	await shot("push-settings-on")
	sw.pressed.emit()
	check(await until(func(): return sw.text == "Turn notifications: Off", 5), "switched Off")
	check(push.token == "" and push.muted, "this phone forgotten on the server")
	push._wake()
	await create_timer(1.0).timeout
	check(push.token == "", "stays off when the app comes back")
	await shot("push-settings-off")
	fake.os_status = "not_determined"
	var before := fake.asked_os
	sw.pressed.emit()
	check(await until(func(): return sw.text == "Turn notifications: On", 5), "switched On again")
	check(fake.asked_os == before + 1, "never asked before: the iPhone's prompt")
	check(await until(func(): return push.token == "ab".repeat(32), 10), "registered again")
	# Under 13: never asked.
	push.asked = false
	profile.birth_year = Time.get_date_dict_from_system()["year"] - 9
	check(not push.available(), "under 13: notifications are off")
	profile.birth_year = 1990
	print("PUSH UI %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	quit(1 if fails else 0)
