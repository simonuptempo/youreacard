extends SceneTree
## Home screen with online games (run_invites_ui.sh, BEN=rematch_b.ts TEST=home_ui):
## opening the app with one game going and your turn goes straight to it; otherwise the
## game's tile shows a badge with the number of games going.
var fails := 0
var out := OS.get_environment("OUT")
func _initialize(): run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("A FAIL: ", what)
	else:
		print("A ok   ", what)
func until(cond: Callable, secs := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t > secs * 1000: return false
		await process_frame
	return true

func run():
	var profile := root.get_node("Profile")
	profile.birth_year = 1990; profile.birth_month = 1
	profile.onboarded = true; profile.launch_checked = true
	profile.clear_saved_game()
	var Online := root.get_node("Online")
	root.get_node("Push").asked = true
	if await Online.sign_in_guest("Ana") != "":
		print("HOME UI FAILED (no server)"); quit(1); return
	var r := await YQOnline.call_fn(Online, "create_invite")
	var code: String = r["data"]["code"]
	FileAccess.open("/tmp/yqr_code.txt", FileAccess.WRITE).store_string(code)
	var gid := ""
	for i in 100:
		r = await YQOnline.call_fn(Online, "respond_invite", {"code": code, "accept": true})
		if r["ok"]:
			gid = str(r["data"]["game_id"]); break
		await create_timer(0.3).timeout
	check(gid != "", "a Yass Queen game with Ben, Ana to move")
	# Opening the app: one game, my turn -> straight to it.
	profile.launch_checked = false
	change_scene_to_file("res://scenes/home.tscn")
	check(await until(func(): return current_scene != null and current_scene.scene_file_path.ends_with("yass_queen/scenes/game.tscn"), 15), "opening the app went straight to my turn")
	await create_timer(1.0).timeout
	check(current_scene.get("_game_id") == gid, "the right game")
	# Back to the home screen: a 1 on Yass Queen.
	change_scene_to_file("res://scenes/home.tscn")
	await until(func(): return current_scene != null and current_scene.get("_tiles") != null and current_scene._tiles.has("yass_queen"), 10)
	check(await until(func(): return current_scene._tiles["yass_queen"].get_node_or_null("Badge") != null, 15), "badge on Yass Queen")
	var badge = current_scene._tiles["yass_queen"].get_node_or_null("Badge")
	check(badge != null and badge.get_child(0).text == "1", "it says 1")
	check(current_scene._tiles["gem_heist"].get_node_or_null("Badge") == null, "no badge on Gem Heist")
	var st: Label = current_scene._tiles["yass_queen"].get_node("Status")
	check(st.text.begins_with("Your turn"), "Your turn · 1 online game going: " + st.text)
	if out != "":
		await create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("home-badge.png"))
	print("HOME UI OK" if fails == 0 else "HOME UI FAILED (%d)" % fails)
	quit(0 if fails == 0 else 1)
