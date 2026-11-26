extends SceneTree
## Scoring, the free first miss, bonus levels, counterweights, buying and revival.
var fails := 0
func _initialize(): run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)
func right(g: SeeSaw): return g.answer(g.question().answer)
func wrong(g: SeeSaw): return g.answer((int(g.question().answer) + 1) % g.question().options.size())
func start(g: SeeSaw):
	g.start_round()
	g.hide_cards()
func clear(g: SeeSaw):
	start(g)
	while g.phase == "ask": right(g)
	g.next_round()
func run():
	var g := SeeSaw.new().setup(7)
	start(g)
	check(g.questions.size() == 1 and g.cards.size() == 1, "level 1: 1 card, 1 question")
	check(right(g).points == 60, "level 1: 10 + 50 for clearing")
	check(g.points == 60 and g.level == 2, "on to level 2")
	g.next_round(); start(g)
	check(g.questions.size() == 2, "level 2: 2 questions")
	right(g); right(g)
	check(g.points == 150, "level 2 points %d" % g.points)
	g.next_round()
	clear(g); clear(g)          # levels 3 and 4
	check(g.lives == 3 and g.level == 5, "no counterweight before level 5")
	clear(g)
	check(g.lives == 4, "level 5 earns a counterweight")
	var remembered = g.history[5].duplicate(true)
	start(g)                   # level 6
	while g.phase == "ask": right(g)
	check(g.bonus_pending and g.lives == 4, "level 6: bonus coming, no counterweight")
	g.next_round()
	check(g.bonus_active and g.bonus_level == 5 and g.cards == remembered, "bonus asks about level 5's cards")
	var before := g.points
	var res = wrong(g)
	check(res.bonus and g.lives == 4 and g.points == before and g.streak == 0, "missed bonus costs nothing")
	g.next_round()
	check(g.phase == "ready" and g.level == 7, "on to level 7")
	# Free first miss, then misses cost a life.
	start(g); res = wrong(g); g.next_round()
	check(res.get("free_miss", false) and g.lives == 4 and g.level == 7, "first miss is free")
	start(g); res = wrong(g); g.next_round()
	check(not res.get("free_miss", false) and g.lives == 3, "second miss costs a weight")
	check(not g.restore_counterweight(), "can't buy past three")
	g.lives = 2
	var pts := g.points
	check(g.restore_counterweight() and g.points == pts - 250 and g.lives == 3, "buy a weight")
	g.points = 249; g.lives = 0; g.phase = "over"; check(not g.restore_counterweight(), "too poor to revive")
	g.points = 250; check(g.restore_counterweight() and g.points == 0 and g.lives == 1 and g.phase == "ready", "revive")
	# Bonus after every even level from 6, about the level just before.
	g = SeeSaw.new().setup(12)
	var callbacks: Array = []
	while g.level <= 13:
		if g.phase == "ready": start(g)
		elif g.phase == "ask":
			if g.bonus_active:
				callbacks.append(g.bonus_level)
				var p := g.points
				res = right(g)
				check(res.points == 50 or res.points == 150, "bonus points")
				check(g.points == p + res.points, "bonus added")
			else: right(g)
		else: g.next_round()
	check(callbacks == [5, 7, 9, 11], "callbacks %s" % [callbacks])
	var screen = load("res://games/see_saw/scenes/game.tscn").instantiate()
	root.add_child(screen)
	screen.g = g
	screen._build_ready()
	await create_timer(0.6).timeout
	await shot("seesaw-points-ready")
	screen.g.lives = 0; screen.g.phase = "over"; screen._game_over()
	await create_timer(0.6).timeout
	await shot("seesaw-points-landed")
	check(screen.g.restore_counterweight(), "revive from the landed screen")
	screen._build_ready()
	if fails == 0:
		print("SEE SAW POINTS OK: scoring, free miss, callback levels, no-risk bonus, purchase limits and revival")
	quit(1 if fails else 0)
func shot(name: String):
	if OS.get_environment("OUT") == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("OUT") + "/" + name + ".png")
