extends SceneTree
## How to Play tutorials for War and Piece, See Saw, Dire Straights and Yass Queen:
## open each from its menu's How to Play button, step through every step (letting the
## animation play), use Replay and Back, then Done returns to the menu.
## Set OUT=<folder> to save a screenshot of every step.
var fails := 0
var out := OS.get_environment("OUT")

func _initialize(): run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)

func run():
	var pr = root.get_node("Profile")
	pr.birth_year = 1990; pr.onboarded = true; pr.launch_checked = true
	var games := [
		["war_and_piece", "HowToPlay", 6],
		["see_saw", "HowToPlay", 7],
		["dire_straights", "Rules", 6],
		["yass_queen", "Rules", 7],
	]
	for gm in games:
		var id: String = gm[0]
		change_scene_to_file("res://games/%s/scenes/main.tscn" % id)
		await create_timer(0.4).timeout
		var menu := current_scene
		var btn: Button = menu.get_node_or_null(gm[1])
		check(btn != null, id + ": How to Play button")
		if btn == null:
			continue
		btn.pressed.emit()
		await create_timer(0.5).timeout
		var tut = current_scene
		check(tut.get_script().resource_path.ends_with("tutorial.gd"), id + ": opens the tutorial")
		check(tut.steps.size() == gm[2], "%s: %d steps" % [id, gm[2]])
		for i in tut.steps.size():
			check(tut.step_index() == i, "%s: on step %d" % [id, i + 1])
			check(tut.stage.get_child_count() > 0, "%s step %d has a scene" % [id, i + 1])
			await create_timer(4.6).timeout          # let the animation finish
			if out != "":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out.path_join("%s-%d.png" % [id, i + 1]))
			if i == 1:
				tut.get_node("Replay").pressed.emit()
				await process_frame
				check(tut.step_index() == 1, id + ": replay stays on the step")
				tut.get_node("BackStep").pressed.emit()
				await process_frame
				check(tut.step_index() == 0, id + ": back")
				tut.get_node("Next").pressed.emit()
				await process_frame
			if i < tut.steps.size() - 1:
				tut.get_node("Next").pressed.emit()
				await process_frame
		check(tut.get_node("Play").visible and tut.get_node("Next").text == "Done", id + ": last step has Play and Done")
		var pz = tut.stage.get_node_or_null("Personalize")
		if pz != null:
			var last: int = tut.step_index()
			pz.pressed.emit()
			await create_timer(0.6).timeout
			check(current_scene.has_method("_leave"), id + ": Personalize opens My Cards")
			current_scene._leave()
			await create_timer(0.6).timeout
			tut = current_scene
			check(tut.has_method("step_index") and tut.step_index() == last, id + ": back from My Cards to the same step")
		tut.get_node("Next").pressed.emit()
		await create_timer(0.4).timeout
		check(current_scene.get_script().resource_path.ends_with(("menu.gd" if id == "war_and_piece" else "main.gd")), id + ": Done returns to the menu")
		print("%s tutorial: %d steps" % [id, gm[2]])
	if fails == 0:
		print("TUTORIALS OK")
	quit(1 if fails else 0)
