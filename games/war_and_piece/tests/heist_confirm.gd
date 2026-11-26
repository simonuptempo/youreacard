extends SceneTree
## The steal picker: "Tap to steal", the big button follows it, Cancel restores.
var screen: Control
var fails := 0
var out := OS.get_environment("OUT")
func _initialize() -> void: _run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)
func shot(name: String) -> void:
	await create_timer(0.12).timeout
	if out == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
func settle() -> void:
	await process_frame
	while screen._bot_running or screen._busy: await process_frame
func fixture() -> WarState:
	var g := WarState.new(); g.setup(["You", "Computer"], 6)
	var deck := WarCards.build_deck()
	for p in 2:
		g.stock(p).clear()
		for rank in ([7, 7, 9, 3, 4] if p == 0 else [7, 9, 9, 9, 5, 6]):
			for c in deck:
				if c.rank == rank: g.hand(p).append(c); deck.erase(c); break
	g.unclaimed = deck; g.round_number = 2; g.shield_draws = [[], []]; g.shields = [0, 0]; g.shield_pool = 2; g._plan_heists()
	return g
func choices() -> Array:
	return screen._heist_picker.get_children().filter(func(c): return c is Button and c.name != "Cancel")
func _run() -> void:
	screen = load("res://games/war_and_piece/scenes/game.tscn").instantiate(); root.add_child(screen)
	screen.g = fixture(); screen._reduced_motion = true; screen._build_mode()
	await settle()
	check(screen.g.piece_actor() == 0, "my heist first")
	check(screen._main_btn.text == "Tap a stack for your heist", "start text: " + screen._main_btn.text)
	# Several choices: the big button points at the cards and can't be pressed.
	screen._inspect_group(9)
	check(choices().size() == 3, "three 9s to steal, got %d" % choices().size())
	check(screen._main_btn.text == "Tap a card above to steal it" and screen._main_btn.disabled, "several: " + screen._main_btn.text)
	check(screen._heist_picker.get_child(0).text == "Tap to steal", "header")
	await shot("heist-picker-several")
	screen._heist_picker.get_node("Cancel").pressed.emit(); await process_frame
	check(screen._main_btn.text == "Tap a stack for your heist" and not screen._main_btn.disabled, "cancel restores: " + screen._main_btn.text)
	# One choice: the big button names the card and steals it.
	screen._inspect_group(7)
	check(choices().size() == 1, "one 7 to steal")
	var want: Dictionary = screen._heist_picker.get_meta("options")[0]
	check(screen._main_btn.text == "Steal the " + WarCards.card_name(want) and not screen._main_btn.disabled, "one: " + screen._main_btn.text)
	await shot("heist-picker-one")
	var before: int = screen.g.hand(0).size()
	screen._main_btn.pressed.emit(); await settle()
	check(screen.g.hand(0).any(func(c): return c.rank == want.rank and c.suit == want.suit), "the yellow button stole the card")
	check(not is_instance_valid(screen._heist_picker), "picker closed")
	await shot("heist-after-steal")
	print("hand %d -> %d, button: %s" % [before, screen.g.hand(0).size(), screen._main_btn.text])
	if fails == 0: print("HEIST CONFIRM OK")
	quit(1 if fails else 0)
