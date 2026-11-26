extends SceneTree
## The three Shield notes: found one in War, starting Piece with one, your heist blocked.
var screen: Control
var fails := 0
var out := OS.get_environment("OUT")
func _initialize() -> void: _run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)
func shot(name: String) -> void:
	await create_timer(0.3).timeout
	if out == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
func note() -> String:
	var n = screen.get_node_or_null("ShieldNote")
	if n == null: return ""
	var t := ""
	for l in n.find_children("*", "Label", true, false): t += l.text
	return t
func settle() -> void:
	await process_frame
	var t := Time.get_ticks_msec()
	while (screen._bot_running or screen._busy or screen._animating) and Time.get_ticks_msec() - t < 20000:
		if screen._animating and screen._main_btn.text in ["Go to war!", "Yet another war!"]:
			screen._war_continue = true
		await process_frame
func piece_fixture(my_shields: int, their_shields: int) -> WarState:
	var g := WarState.new(); g.setup(["You", "Mei"], 6)
	var deck := WarCards.build_deck()
	for p in 2:
		g.stock(p).clear()
		for rank in ([7, 7, 9, 3, 4] if p == 0 else [7, 9, 9, 9, 5, 6]):
			for c in deck:
				if c.rank == rank: g.hand(p).append(c); deck.erase(c); break
	g.unclaimed = deck; g.round_number = 2; g.shield_draws = [[], []]; g.shields = [my_shields, their_shields]; g.shield_pool = 2 - my_shields - their_shields; g._plan_heists()
	return g
func _run() -> void:
	# 1. Found during War.
	screen = load("res://games/war_and_piece/scenes/game.tscn").instantiate(); root.add_child(screen)
	screen._reduced_motion = true
	await settle()
	var g: WarState = screen.g
	g.shield_draws = [[g.stock(0).size() - 2], []]
	g.shield_pool = 1
	screen._my_shields = int(g.shields[0])
	var flips := 0
	while g.shields[0] == 0 and flips < 10 and g.phase() == "war":
		flips += 1
		screen._on_flip()
		await settle()
	check(g.shields[0] == 1, "found a shield after %d flips" % flips)
	check(note().begins_with("One of those face-down cards was a secret Shield"), "found note: " + note())
	await shot("shield-found")
	screen.get_node("ShieldNote").pressed.emit()
	await process_frame
	screen._on_flip(); await settle()
	check(note() == "", "no repeat note on the next flip")
	screen.queue_free(); await process_frame
	# 2. Piece starts with a shield.
	screen = load("res://games/war_and_piece/scenes/game.tscn").instantiate(); root.add_child(screen)
	screen.g = piece_fixture(2, 0); screen._reduced_motion = true; screen._build_mode()
	await process_frame
	check(note() == "Starting this round with 2 Shields", "piece start: " + note())
	await shot("shield-piece-start")
	screen.queue_free(); await process_frame
	# 3. Your heist is blocked.
	screen = load("res://games/war_and_piece/scenes/game.tscn").instantiate(); root.add_child(screen)
	screen.g = piece_fixture(0, 1); screen._reduced_motion = true; screen._build_mode()
	await process_frame
	check(note() == "", "no start note without a shield")
	check(screen.g.piece_actor() == 0, "my heist first")
	screen._heist_rank(7); await settle()
	check(note() == "Mei blocked your heist with a Shield.", "blocked: " + note())
	await shot("shield-blocked")
	if fails == 0: print("SHIELD NOTES OK: found in War, starting Piece, heist blocked")
	quit(1 if fails else 0)
