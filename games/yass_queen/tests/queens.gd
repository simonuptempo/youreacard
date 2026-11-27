extends SceneTree
## The four Queens: Hearts is you (an invitation until you add yourself), Diamonds is
## Nana Bea, Spades Juno, Clubs Amara. Set OUT=<folder> to save screenshots.
var fails := 0
func _initialize(): run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)
func run():
	var pr = root.get_node("Profile")
	pr.birth_year = 1990; pr.onboarded = true; pr.launch_checked = true
	pr.slots.erase("you")
	change_scene_to_file("res://games/yass_queen/scenes/main.tscn")
	await create_timer(0.4).timeout
	var want := {"H": "This could be you!", "D": "Nana Bea", "S": pr.face_name("trickster"), "C": pr.face_name("mastermind")}
	for s in want:
		var q = current_scene.get_node("Queen" + s)
		check(q.shown_name() == want[s], "Queen of %s is %s (got %s)" % [s, want[s], q.shown_name()])
	check(current_scene.get_node_or_null("QueenHint") != null, "a hint to put yourself on the Queen of Hearts")
	var out := OS.get_environment("OUT")
	if out != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("yq-queens-menu.png"))
	current_scene.get_node("QueenH").tapped.emit(null)
	await create_timer(0.5).timeout
	check(pr.edit_slot == "you", "tapping her opens My Cards on your card")
	if fails == 0:
		print("YASS QUEEN QUEENS OK")
	quit(1 if fails else 0)
