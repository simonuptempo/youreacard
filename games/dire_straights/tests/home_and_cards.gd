extends SceneTree
## Dire Straights from the home screen: the 3rd tile opens its menu; My Cards shows the
## See Saw characters 2 to Ace (no counterweight); Back returns to the Dire Straights menu.
var fails := 0
func _initialize(): run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)
func run():
	var pr = root.get_node("Profile")
	pr.birth_year = 1990; pr.onboarded = true; pr.launch_checked = true
	change_scene_to_file("res://scenes/home.tscn")
	await create_timer(0.4).timeout
	var names: Array = current_scene.find_children("*", "Button", true, false).map(func(b): return b.accessibility_name).filter(func(n): return n != "")
	check(names.has("Gem Heist") and names.has("War and Piece") and names.has("See Saw") and names.has("Dire Straights"), "four games: %s" % [names])
	var tiles: Array = current_scene.find_children("*", "Button", true, false).filter(func(b): return b.accessibility_name != "")
	var order: Array = tiles.map(func(b): return b.accessibility_name)
	check(order == ["Gem Heist", "War and Piece", "Dire Straights", "Yass Queen", "See Saw"], "five games in order: %s" % [order])
	check(tiles[-1].get_global_rect().end.y <= 1210, "the 5th tile fits with a margin (%d)" % tiles[-1].get_global_rect().end.y)
	check(not tiles[3].disabled, "Yass Queen: playable")
	if OS.get_environment("OUT") != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("OUT").path_join("home.png"))
		var big := CardGameEmblem.new()
		big.kind = "yass_queen"
		big.size = Vector2(540, 450)
		big.position = Vector2(90, 400)
		var bg := ColorRect.new()
		bg.color = Color("#1d1830")
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		current_scene.add_child(bg)
		current_scene.add_child(big)
		await create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("OUT").path_join("yq-logo.png"))
		bg.queue_free()
		big.queue_free()
	var tile: Button = current_scene.find_children("*", "Button", true, false).filter(func(b): return b.accessibility_name == "Dire Straights")[0]
	check(tile.get_global_rect().end.y <= 1280, "the 4th tile fits on screen (%d)" % tile.get_global_rect().end.y)
	tile.pressed.emit()
	await create_timer(0.4).timeout
	check(current_scene.scene_file_path.ends_with("dire_straights/scenes/main.tscn"), "opened the menu")
	current_scene.get_node("MyCards").pressed.emit()
	await create_timer(0.5).timeout
	var slots: Array = current_scene._slots()
	check(slots.size() == 13 and not slots.has("boss") and slots[0] == "bill1" and slots[-1] == "mastermind", "13 character slots: %s" % [slots])
	check(load("res://scripts/voice_recorder.gd").prompts("trickster", "dire_straights").is_empty(), "no voice lines to record")
	current_scene._leave()
	await create_timer(0.4).timeout
	check(current_scene.scene_file_path.ends_with("dire_straights/scenes/main.tscn"), "back to the Dire Straights menu")
	if fails == 0: print("DIRE STRAIGHTS HOME AND CARDS OK")
	quit(1 if fails else 0)
