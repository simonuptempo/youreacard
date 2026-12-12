extends SceneTree
## Rematch on the results screen (server/test/run_invites_ui.sh with BEN=rematch_b.ts TEST=rematch_ui):
## Ana loses, asks for a rematch, Ben says yes: the new game opens by itself with Ana to move.
## Then Ben asks after the next game, and Ana says no right on her results screen.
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
	await create_timer(0.5).timeout
	if out == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
func until(cond: Callable, secs := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t > secs * 1000: return false
		await process_frame
	return true
func table(): return current_scene if current_scene != null and current_scene.has_method("_poll_once") else null
func rematch(): return current_scene.find_child("Rematch", true, false) if current_scene != null else null
func btn(name: String) -> Button: return rematch().find_child(name, true, false) if rematch() != null else null
func text() -> String:
	var r = rematch()
	return r.get_node("RematchText").text if r != null else ""

func run():
	var profile := root.get_node("Profile")
	profile.birth_year = 1990; profile.birth_month = 1
	profile.onboarded = true; profile.launch_checked = true
	var Online := root.get_node("Online")
	root.get_node("Push").asked = true
	if await Online.sign_in_guest("Ana") != "":
		print("REMATCH UI FAILED (no server)"); quit(1); return
	var r := await YQOnline.call_fn(Online, "create_invite")
	FileAccess.open("/tmp/yqr_code.txt", FileAccess.WRITE).store_string(r["data"]["code"])
	var code: String = r["data"]["code"]
	var g1 := ""
	for i in 100:
		r = await YQOnline.call_fn(Online, "respond_invite", {"code": code, "accept": true})
		if r["ok"]:
			g1 = str(r["data"]["game_id"]); break
		await create_timer(0.3).timeout
	check(g1 != "", "Ben joined, game 1 dealt")
	await YQOnline.call_fn(Online, "resign", {"game_id": g1})   # Ana loses game 1
	FileAccess.open("/tmp/yqr_game1.txt", FileAccess.WRITE).store_string(g1)
	YQOnline.game_id = g1
	change_scene_to_file("res://games/yass_queen/scenes/game.tscn")
	check(await until(func(): return btn("RematchRematch") != null, 20), "results screen: Rematch?")
	await shot("rematch-1-ask")
	btn("RematchRematch").pressed.emit()
	check(await until(func(): return text().begins_with("Asked Ben"), 10), "Asked Ben for a rematch… " + text())
	await shot("rematch-2-waiting")
	check(await until(func(): return table() != null and table()._game_id != g1 and table()._game_id != "" and table().g != null, 30), "Ben said yes: the new game opened by itself")
	var g2: String = table()._game_id
	await create_timer(2.0).timeout
	check(table().g.turn == 0, "Ana (who lost) goes first")
	await shot("rematch-3-new-game")
	# Game 2: Ana resigns again, Ben asks; Ana sees it on her results screen and says no.
	await YQOnline.call_fn(Online, "resign", {"game_id": g2})
	YQOnline.game_id = g2
	change_scene_to_file("res://games/yass_queen/scenes/game.tscn")
	await until(func(): return rematch() != null, 20)
	FileAccess.open("/tmp/yqr_over2.txt", FileAccess.WRITE).store_string("1")
	check(await until(func(): return btn("RematchYes") != null, 20), "Ben wants a rematch! Yes / No: " + text())
	await shot("rematch-4-they-ask")
	btn("RematchNo").pressed.emit()
	check(await until(func(): return btn("RematchRematch") != null, 10), "said no: back to Rematch?")
	await create_timer(3.0).timeout
	print("REMATCH UI OK" if fails == 0 else "REMATCH UI FAILED (%d)" % fails)
	quit(0 if fails == 0 else 1)
